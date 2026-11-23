#!/usr/bin/env bash
# runner: inline
# mode: once
# timeout: 30d
# Copies the crawl from the ClickHouse Cloud service in MARKETING_CH_* (config.env), table default.minicrawl_processed, in domain ranges, each staged, verified and appended whole.
#
# The Cloud service runs the crawler: it inserts the raw curl transcripts into default.minicrawl
# and a materialized view (views.minicrawl_processor) parses them into default.minicrawl_processed,
# whose columns are ours. As of 2026-11-23 that is 616 M rows from 2024-06-08 on, 18.15 TiB
# compressed and 129 TiB uncompressed - the HTML and the curl log are almost all of it. Only the
# parsed table is copied: it carries the HTML too (converted_content, re-encoded to UTF-8) and the
# log, so the raw table would be the same bytes a second time.
#
# Three things about the source shape the copy:
#
# - IT IS LIVE. The crawler restarted on 2026-11-20 and adds rows to the current day as it goes,
#   so the copy is pinned to a cutoff: every slice takes date <= CUTOFF, the day before yesterday
#   when the first run starts, written to the state dir and reused by every later run. A slice
#   copied on the tenth day of this load holds exactly the days a slice copied on the first did.
#   update/run.sh takes the days after the cutoff.
# - It has duplicate rows: a (domain, date) pair inserted twice, byte-identical, 390,751 of them
#   in June 2024, 271,742 in September 2025 and about half of every day since the restart. The
#   copy keeps one (LIMIT 1 BY domain, date), which is what our ReplacingMergeTree would do
#   anyway, and the check compares against the source deduplicated the same way.
# - rank is a String there; every value is numeric (checked 2026-11-23) and toUInt32 fails loudly
#   rather than writing a zero if that ever stops being true.
#
# A unit of work is a range of domain, the first column of the sort key on both sides, so every
# slice is a primary key range at the source and here. A date range would be the natural unit
# and is ruinous: the source cannot prune on the second key column, so each day would read all
# 18 TiB. A slice is built in a staging table of its own, its row count and a hash compared with
# the source's for the same range, and only then moved into the table. A slice with any rows in
# the main table therefore arrived whole, which makes a re-run safe: it skips those and rebuilds
# the rest. The boundaries come from a deterministic sample and are cached.
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
source "$DATASET_DIR/lib.sh"
ensure_prereqs clickhouse
cloud_require
create_tables
# The table reuses the UUID of the raw table it replaced (lib/table-uuid.sh of the name); see
# the query-condition-cache note in docs/ - cheap, and only needed once, but harmless to repeat.
ch_query "SYSTEM DROP QUERY CONDITION CACHE" >/dev/null 2>&1 || true

SLICES="${MINICRAWL_SLICES:-256}"
PAR="${MINICRAWL_PARALLEL:-4}"
CUTOFF="$(minicrawl_cutoff)"
log "copying every day up to and including $CUTOFF"

bounds_file="$STATE_DIR/bounds.hex"
if [ ! -s "$bounds_file" ]; then
    log "computing $((SLICES - 1)) domain boundaries from a 1/1000 sample of the source"
    # Sampled by domain, so a sampled domain brings all its days and the quantiles are of rows.
    cloud_client --query "
        SELECT hex(arrayJoin(arrayDistinct(arrayMap(i -> a[toUInt64(intDiv(i * length(a), $SLICES)) + 1], range(1, $SLICES)))))
        FROM (SELECT arraySort(groupArray(domain)) AS a FROM \`$CLOUD_DB\`.\`$CLOUD_SRC\` WHERE cityHash64(domain) % 1000 = 0)
        FORMAT TSV" > "$bounds_file.tmp" || die "could not compute the boundaries"
    [ -s "$bounds_file.tmp" ] || die "the boundary query returned nothing"
    mv "$bounds_file.tmp" "$bounds_file"
fi
mapfile -t B < "$bounds_file"
N=$(( ${#B[@]} + 1 ))

# slice_cond <i>: half-open domain range; the first and last are open-ended.
slice_cond() {
    local i="$1" c=()
    [ "$i" = 0 ] || c+=("domain >= unhex('${B[i-1]}')")
    [ "$i" = $((N - 1)) ] || c+=("domain < unhex('${B[i]}')")
    [ ${#c[@]} -gt 0 ] || c+=(1)
    printf '%s' "${c[0]}${c[1]:+ AND ${c[1]}}"
}

slice_done() {
    [ "$(ch_query "SELECT count() > 0 FROM \`$DB\`.minicrawl WHERE $(slice_cond "$1") AND date <= '$CUTOFF'")" = 1 ]
}

load_slice() {
    local i="$1" cond s want got
    cond="$(slice_cond "$i") AND date <= '$CUTOFF'"
    want="$(cloud_check "$cond")" || { warn "slice $i: could not check the source"; return 1; }
    [ "$(cut -f1 <<<"$want")" != 0 ] || { log "slice $i: empty"; return 0; }
    s="$(create_staging minicrawl "minicrawl_staging_$(printf '%03d' "$i")")"
    log "slice $i/$N: copying $(printf "%'d" "$(cut -f1 <<<"$want")") rows"
    cloud_copy_into "$s" "$cond" \
        || { warn "slice $i: the copy failed; $s will be rebuilt on the next run"; return 1; }
    got="$(local_check "$s" "$cond")"
    [ "$got" = "$want" ] || { warn "slice $i: staged [$got], the source has [$want]; $s is left for inspection"; return 1; }
    append_from_staging minicrawl "$s"
    log "slice $i/$N: done, $(printf "%'d" "$(cut -f1 <<<"$got")") rows"
}

pending=()
for (( i = 0; i < N; i++ )); do
    slice_done "$i" || pending+=("$i")
done
# MINICRAWL_ONLY=<i> loads that one slice and stops: a smoke test of the whole path on 1/N of the data.
if [ -n "${MINICRAWL_ONLY:-}" ]; then
    load_slice "$MINICRAWL_ONLY" || die "slice $MINICRAWL_ONLY failed"
    log "slice $MINICRAWL_ONLY loaded; MINICRAWL_ONLY is set, so stopping here"
    exit 0
fi
log "$N slices, ${#pending[@]} to load, $PAR at a time"
for i in "${pending[@]}"; do
    while [ "$(jobs -rp | wc -l)" -ge "$PAR" ]; do wait -n || true; done
    ( load_slice "$i" ) &
done
wait

failed=0
for (( i = 0; i < N; i++ )); do
    slice_done "$i" || { warn "slice $i is not loaded"; failed=$((failed + 1)); }
done
[ "$failed" = 0 ] || die "$failed of $N slices are missing; re-run to continue"

want="$(cloud_check "date <= '$CUTOFF'")" || die "could not check the source"
got="$(local_check minicrawl "date <= '$CUTOFF'")"
[ "$got" = "$want" ] || die "the table has [$got], the source [$want]"
log "done: $(printf "%'d" "$(cut -f1 <<<"$got")") rows up to $CUTOFF, count and hash equal to the source"
