#!/usr/bin/env bash
# runner: inline
# mode: once
# timeout: 6h
# Every MBTA GTFS schedule since 2009 from the LAMP archive: 31 GTFS files, ~330 parquet files,
# 1.6 GB. A table is rebuilt (staging, then an atomic swap) when any of its archive files has a new
# ETag or a year has appeared, and only those years are read again; the rest are copied from the
# table. In practice a daily run re-reads the current year, which LAMP rewrites every night.
#
#   MBTA_GTFS_ONLY="stops trips"    rebuild just these files (smoke tests; skips the ledger check)
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
source "$DATASET_DIR/lib.sh"
ensure_prereqs clickhouse curl
create_tables

survey="$WORK_DIR/survey.tsv"
mbta_gtfs_survey "$survey"
log "archive: $(wc -l < "$survey") parquet files, $(awk -F'\t' '{s += $6} END {printf "%.2f GB", s / 1e9}' "$survey")"

# A file the ledger has and the archive no longer offers would quietly leave old rows behind, or,
# rebuilt, quietly lose them. Neither is a decision for a cron job.
gone="$(ch_query "SELECT file || ' ' || toString(archive_year) FROM \`$DB\`.mbta_gtfs_files FINAL ORDER BY 1" \
        | grep -vxFf <(awk -F'\t' '{print $1 " " $2}' "$survey") || true)"
[ -z "$gone" ] || die "in the ledger but no longer in the archive: $(tr '\n' ',' <<<"$gone")"

for f in ${MBTA_GTFS_ONLY:-$MBTA_GTFS_FILES}; do
    if [ -n "${MBTA_GTFS_ONLY:-}" ]; then
        mbta_gtfs_load "$f" "$survey"
        continue
    fi
    # The years whose file is new, or has another ETag than the one loaded.
    changed="$(awk -F'\t' -v f="$f" 'NR == FNR {have[$1] = $2; next} $1 == f && have[$2] != $4 {print $2}' \
        <(ch_query "SELECT archive_year, etag FROM \`$DB\`.mbta_gtfs_files FINAL WHERE file = '$f' FORMAT TSV") "$survey" | sort -n | paste -sd,)"
    if [ -n "$changed" ]; then
        mbta_gtfs_load "$f" "$survey" "$changed"
    elif [ "$(ch_query "SELECT sum(rows) FROM \`$DB\`.mbta_gtfs_files FINAL WHERE file = '$f'")" != "$(table_rows "mbta_gtfs_$f")" ]; then
        warn "mbta_gtfs_$f does not hold the rows its ledger records; rebuilding it"
        mbta_gtfs_load "$f" "$survey"
    fi
done
log "done: $(table_rows mbta_gtfs_stop_times) stop times, $(table_rows mbta_gtfs_trips) trips, $(ch_query "SELECT count() FROM \`$DB\`.mbta_gtfs_feed_info") schedule versions"
