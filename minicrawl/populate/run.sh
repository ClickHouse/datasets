#!/usr/bin/env bash
# runner: inline
# mode: once
# timeout: 30d
# Copies the crawl from the ClickHouse Cloud service in MARKETING_CH_* (config.env), table default.minicrawl_processed, in domain ranges, each verified against the source by count and hash.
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
# - It has more than one row for some (domain, date) pairs: 390,751 extra in June 2024 and
#   271,742 in September 2025, which are second crawls of the same day hours later, and about
#   half of every day since the restart, which are byte-identical re-inserts. One row per pair is
#   kept - the later crawl, chosen deterministically (mc_pick in lib.sh explains why that matters)
#   - and the check compares against the source deduplicated the same way.
# - rank is a String there; every value is numeric (checked 2026-11-23) and toUInt32 fails loudly
#   rather than writing a zero if that ever stops being true.
#
# A unit of work is a range of domain, the first column of the sort key on both sides, so every
# slice is a primary key range at the source and here. A date range would be the natural unit
# and is ruinous: the source cannot prune on the second key column, so each day would read all
# 18 TiB. The boundaries come from a deterministic sample and are cached.
#
# NO STAGING TABLE, against the usual rule for long inserts, and the reason is measured. A slice
# staged and compacted before its move spent 29 minutes copying and then 2 h 6 min in
# compact_staging: every merge rebuilds the text index of converted_content, and HTML split on
# non-alphanumerics has an enormous vocabulary (one merge of 5.4 GiB took 16 minutes and 12 GiB).
# Compaction bought nothing else - the source's own 6-day parts hold converted_content at 11.8:1,
# so compression does not need a domain's days side by side. So slices insert straight into the
# table, as lib/cloud-import.sh does for adsb, and the merges happen in the background at the
# pool's pace instead of in front of each slice.
#
# What staging gave - a failure leaves nothing behind - comes from the same two phases as
# cloud_copy: a slice is marked done only after its range here matches the source by count and
# hash, and before any copying starts, every unmarked slice that holds rows (an interrupted run)
# has its range cleared with a lightweight DELETE, serially, with nothing else writing. The
# ranges are disjoint, so a slice's check sees only its own rows.
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
source "$DATASET_DIR/lib.sh"
ensure_prereqs clickhouse
cloud_require
create_tables
# The table reuses the UUID of the raw table it replaced (lib/table-uuid.sh of the name), and the
# query condition cache keys on the UUID - see docs/. Harmless to repeat.
ch_query "SYSTEM DROP QUERY CONDITION CACHE" >/dev/null 2>&1 || true

SLICES="${MINICRAWL_SLICES:-512}"
PAR="${MINICRAWL_PARALLEL:-8}"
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
marks="$STATE_DIR/populate.done.d"; mkdir -p "$marks"

# slice_cond <i>: half-open domain range; the first and last are open-ended.
slice_cond() {
    local i="$1" c=()
    [ "$i" = 0 ] || c+=("domain >= unhex('${B[i-1]}')")
    [ "$i" = $((N - 1)) ] || c+=("domain < unhex('${B[i]}')")
    [ ${#c[@]} -gt 0 ] || c+=(1)
    printf '%s AND date <= %s' "${c[0]}${c[1]:+ AND ${c[1]}}" "'$CUTOFF'"
}

load_slice() {
    local i="$1" cond want got
    cond="$(slice_cond "$i")"
    want="$(cloud_check "$cond")" || { warn "slice $i: could not check the source"; return 1; }
    if [ "$(cut -f1 <<<"$want")" = 0 ]; then touch "$marks/$i"; log "slice $i: empty"; return 0; fi
    log "slice $i/$N: copying $(printf "%'d" "$(cut -f1 <<<"$want")") rows"
    cloud_copy_into minicrawl "$cond" \
        || { warn "slice $i: the copy failed; its range is cleared and copied again on the next run"; return 1; }
    got="$(local_check minicrawl "$cond")"
    [ "$got" = "$want" ] || { warn "slice $i: copied [$got], the source has [$want]; cleared and copied again on the next run"; return 1; }
    touch "$marks/$i"
    log "slice $i/$N: done, $(printf "%'d" "$(cut -f1 <<<"$got")") rows"
}

# Repair, before anything writes, and in ONE statement. A lightweight DELETE is a mutation over
# every part that overlaps its range, and on this disk rewriting a part costs a CopyObject per
# file (~0.3 s each, ~250 files); once merges have mixed the slices, every range overlaps most of
# the table's parts. Fifteen separate DELETEs after the 2026-11-27 interruption would each have
# walked the same few hundred parts; one DELETE over the union walks them once.
pending=(); dirty=()
for (( i = 0; i < N; i++ )); do
    [ ! -e "$marks/$i" ] || continue
    pending+=("$i")
    got="$(ch_query "SELECT count() FROM \`$DB\`.minicrawl WHERE $(slice_cond "$i")")"
    [ "${got:-0}" != 0 ] || continue
    warn "slice $i: $got rows left by an interrupted run, clearing before the copy starts"
    dirty+=("($(slice_cond "$i"))")
done
if [ ${#dirty[@]} -gt 0 ]; then
    union="$(printf '%s OR ' "${dirty[@]}")"; union="${union% OR }"
    log "clearing ${#dirty[@]} interrupted slices in one DELETE"
    ch_query "DELETE FROM \`$DB\`.minicrawl WHERE $union" --max_execution_time 0 \
        || die "could not clear the interrupted slices"
    left="$(ch_query "SELECT count() FROM \`$DB\`.minicrawl WHERE $union")"
    [ "$left" = 0 ] || die "$left rows of interrupted slices are still there after the DELETE"
fi

# MINICRAWL_ONLY=<i> loads that one slice and stops: a smoke test of the whole path on 1/N of the data.
if [ -n "${MINICRAWL_ONLY:-}" ]; then
    [ -e "$marks/$MINICRAWL_ONLY" ] || load_slice "$MINICRAWL_ONLY" || die "slice $MINICRAWL_ONLY failed"
    log "slice $MINICRAWL_ONLY loaded; MINICRAWL_ONLY is set, so stopping here"
    exit 0
fi

# Never burn the queue on an outage. When the writer went down for the 26.12 upgrade on
# 2026-12-01 (16:41-17:14 UTC), every worker failed its slice on "Connection refused" in seconds
# and took the next: 123 slices marked failed in half an hour, each costing a re-run. So a slice
# starts only once both ends answer, and three failures in a row - the signature of an outage
# rather than of one bad range - also wait for both ends before going on.
services_up() {
    ch_query "SELECT 1" >/dev/null 2>&1 && cloud_client --query "SELECT 1" >/dev/null 2>&1
}
wait_for_services() {
    local waited=0 limit="${MINICRAWL_WAIT_LIMIT:-21600}"
    services_up && return 0
    warn "the writer or the Cloud source does not answer; waiting (up to $((limit / 3600)) h) before starting more slices"
    until services_up; do
        [ "$waited" -lt "$limit" ] || die "still unreachable after $((limit / 3600)) h; re-run to continue"
        sleep 60; waited=$((waited + 60))
    done
    log "both ends answer again after $((waited / 60)) min; continuing"
}

log "$N slices, ${#pending[@]} to load, $PAR at a time"
fails=0
for i in "${pending[@]}"; do
    while [ "$(jobs -rp | wc -l)" -ge "$PAR" ]; do
        if wait -n; then fails=0; else fails=$((fails + 1)); fi
    done
    if [ "$fails" -ge 3 ]; then
        warn "$fails slices failed in a row"
        sleep 60; wait_for_services; fails=0
    fi
    wait_for_services
    ( load_slice "$i" ) &
done
wait

done_n="$(find "$marks" -type f | wc -l)"
[ "$done_n" = "$N" ] || die "$done_n of $N slices are done; re-run to continue"

want="$(cloud_check "date <= '$CUTOFF'")" || die "could not check the source"
got="$(local_check minicrawl "date <= '$CUTOFF'")"
[ "$got" = "$want" ] || die "the table has [$got], the source [$want]"
log "done: $(printf "%'d" "$(cut -f1 <<<"$got")") rows up to $CUTOFF, count and hash equal to the source"
