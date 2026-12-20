#!/usr/bin/env bash
# runner: inline
# mode: once
# timeout: 30d
# Copies ClickGems' rubygems.downloads (every RubyGems.org download since 2017-06-05, 263 billion rows on 2026-12-15) from the ClickHouse Cloud service in CLICKPY_CH_*, in gem ranges, removing replayed log files and building the aggregates from each range as it lands.
#
# THE SOURCE IS LIVE: an S3Queue loads each hour of Fastly logs as it arrives. So the copy is pinned
# to a cutoff, the day before yesterday when the first run starts, kept in the state dir and reused
# by every later run; update/run.sh takes the days after.
#
# Before any unit, the replay map: the hours in which the ingestion loaded a log file more than
# once, measured on one gem's whole history at the source (lib.sh, cg_replay_map; about an hour).
#
# A unit is a range of the source's sort key, (gem, toDate(timestamp)): a range of gems packed to
# about CLICKGEMS_UNIT_ROWS rows, or, for a gem bigger than that on its own (bundler is 3.8 billion
# rows), a range of that gem's days. The plan comes from the source's downloads_per_day, which sums
# to the raw table year by year; it only shapes the ranges, which are contiguous and open at both
# ends, and each unit is checked against the raw table's own count.
#
# CLICKGEMS_ONLY=<n> loads unit n of the plan and stops: the whole path on one unit, for a smoke test.
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
source "$DATASET_DIR/lib.sh"
ensure_prereqs clickhouse
cloud_require
create_tables

# Rows here are about ten times wider than ClickPy's (41 bytes a row compressed at the source, a
# few hundred uncompressed), so units are a sixth of clickpy's in rows: ~13 GB on the local disk
# each while staged.
TARGET="${CLICKGEMS_UNIT_ROWS:-300000000}"
PAR="${CLICKGEMS_PARALLEL:-2}"

cutoff="$(state_get cutoff)"
if [ -z "$cutoff" ]; then
    cutoff="$(date -u -d '2 days ago' +%F)"
    state_set cutoff "$cutoff"
fi
log "copying every day up to and including $cutoff"

cg_replay_map "$cutoff" || die "could not measure the replays at the source"
cg_prepare

# Small tables first: the aggregates map countries through clickgems_countries.
[ "$(table_rows clickgems_countries)" != 0 ] || cg_copy_small countries clickgems_countries
[ "$(table_rows clickgems_daily_downloads)" != 0 ] \
    || cg_copy_small daily_downloads clickgems_daily_downloads "date, name AS gem, total_downloads, daily_downloads"
cg_refresh_dumps

plan="$STATE_DIR/units.tsv"
if [ ! -s "$plan" ]; then
    log "planning units of about $(printf "%'d" "$TARGET") rows from the source's per-day counts"
    tmp="$WORK_DIR/plan"; mkdir -p "$tmp"
    CLICKGEMS_CLOUD_THREADS=8 cg_cloud --query "
        SELECT hex(gem), sum(count) FROM \`$CLOUD_DB\`.downloads_per_day
        WHERE date <= '$cutoff' GROUP BY gem ORDER BY gem FORMAT TSV" > "$tmp/gems.tsv" \
        || die "could not read the per-gem counts"
    [ -s "$tmp/gems.tsv" ] || die "the per-gem counts are empty"
    cg_pack "$TARGET" - "$cutoff" < "$tmp/gems.tsv" > "$tmp/packed.tsv"
    big="$(awk -F'\t' '$1 == "BIG" { printf "%s%s", (n++ ? "," : ""), "unhex('\''" $2 "'\'')" }' "$tmp/packed.tsv")"
    : > "$tmp/split.tsv"
    if [ -n "$big" ]; then
        CLICKGEMS_CLOUD_THREADS=8 cg_cloud --query "
            SELECT hex(gem), date, sum(count) FROM \`$CLOUD_DB\`.downloads_per_day
            WHERE gem IN ($big) AND date <= '$cutoff' GROUP BY gem, date ORDER BY gem, date FORMAT TSV" \
            | cg_split_big "$TARGET" | cg_bound - "$cutoff" > "$tmp/split.tsv" \
            || die "could not split the big gems"
        [ -s "$tmp/split.tsv" ] || die "splitting the big gems produced nothing"
    fi
    # Every unit ends at the cutoff, open-bottomed ones included: rows dated before 2017 or at 1970
    # (none today, but the index shows lightweight-deleted ones) still belong to a unit.
    { awk -F'\t' '$1 != "BIG"' "$tmp/packed.tsv"; cat "$tmp/split.tsv"; } > "$plan.tmp"
    mv "$plan.tmp" "$plan"
    log "$(wc -l < "$plan") units: $(grep -c '' "$tmp/split.tsv") of them date ranges of $(awk -F'\t' '$1 == "BIG"' "$tmp/packed.tsv" | wc -l) big gems"
fi

if [ -n "${CLICKGEMS_ONLY:-}" ]; then
    IFS=$'\t' read -r lo hi dlo dhi < <(sed -n "${CLICKGEMS_ONLY}p" "$plan")
    [ -n "${lo:-}" ] || die "no unit $CLICKGEMS_ONLY in the plan"
    cg_load_unit "p$CLICKGEMS_ONLY" "$lo" "$hi" "$dlo" "$dhi" || die "unit $CLICKGEMS_ONLY failed"
    log "unit $CLICKGEMS_ONLY loaded: $(cg_cond "$lo" "$hi" "$dlo" "$dhi"); CLICKGEMS_ONLY is set, so stopping here"
    exit 0
fi

log "$(wc -l < "$plan") units, $(find "$STATE_DIR/units.done.d" -name 'p*' 2>/dev/null | wc -l) done, $PAR at a time"
cg_run_units "$plan" "$PAR" p || die "not every unit is done; re-run to continue"

# The whole: what we hold plus what was removed is the source's count to the row.
want="$(CLICKGEMS_CLOUD_THREADS=8 cg_cloud --query "SELECT count() FROM \`$CLOUD_DB\`.downloads WHERE toDate(timestamp) <= '$cutoff'")" || die "could not count the source"
# Every unit ends at the cutoff, so the table holds nothing after it - checked on the per-day table,
# which is small - and a plain count() stands for the cutoff-bounded one. The bounded count scans the
# timestamp column of 263 billion rows and ran the shared writer out of memory on 2026-12-20; the
# plain one used 6.8 MiB (it still reads every part, because one part carries a lightweight delete).
late="$(ch_query "SELECT count() FROM \`$DB\`.clickgems_downloads_per_day WHERE date > '$cutoff'")"
[ "$late" = 0 ] || die "clickgems_downloads_per_day has $late rows after the cutoff $cutoff"
got="$(ch_query "SELECT count() FROM \`$DB\`.clickgems_downloads")"
removed="$(cat "$STATE_DIR"/units.removed.d/* 2>/dev/null | awk '{ s += $1 } END { print s + 0 }')"
[ $(( got + removed )) = "$want" ] || die "clickgems_downloads has $got rows up to $cutoff and $removed were removed as replays; the source has $want"
cg_check_replays
cg_rebuild_totals
state_set populated "$cutoff"
log "done: $(printf "%'d" "$got") downloads up to $cutoff, and $(printf "%'d" "$removed") replayed rows removed, which together are the source's count"
