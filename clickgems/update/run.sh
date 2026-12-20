#!/usr/bin/env bash
# runner: inline
# mode: cron
# schedule: 20 5 * * *
# timeout: 24h
# Daily: copies the days after the last one loaded, up to the day before yesterday, one unit per day, removing replayed log files; reloads a recent window whose days have changed at the source; rebuilds the totals; refreshes the RubyGems.org database tables when a new weekly dump is out.
#
# Reading days across every gem: rubygems.downloads is ordered by (gem, toDate(timestamp)) with no
# partitions, so through the key a day is found only by its second column, and a small gem's few
# granules span months. Measured 2026-12-15: one day selected 1,317,461 of 32,127,103 granules
# (10.8 billion rows read for ~200 million wanted), and counting two days ran over 30 minutes. The
# table's order_by_time projection answers time ranges, but the 64 parts attached on 2025-12-26
# (the history up to then, 182.8 billion rows) lack it, and any part without it sends the query
# through the key. Every part inserted since has it. So the units here write their days as a timestamp
# range and leave those parts out by name (listed from system.parts each run): the two-day count then
# reads 2 of 62 parts and takes 3 seconds. New rows always go into new parts, so the old parts
# hold none of them; the per-day check against the source's downloads_per_day after every window is
# the guard on that.
#
# A unit is a day across every gem, read in one stream; its replays are detected on its own rows and
# on rake's (measured first for the window and added to the map). Every hour's replay rows belong to
# their day alone, which is what makes a window reloadable: its rows in every table and its hours in
# clickgems_downloads_replays can all be deleted exactly.
#
# Why recheck: the source's S3Queue keeps loading files after their day - late deliveries, and the
# replays themselves. The per-day sums of the source's downloads_per_day, which its materialized view
# keeps in step with every insert, are recorded when a window is loaded and compared on the next
# CLICKGEMS_RECHECK_WINDOWS runs; a window whose sums moved is loaded again.
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
source "$DATASET_DIR/lib.sh"
ensure_prereqs clickhouse
cloud_require
create_tables

populated="$(state_get populated)"
[ -n "$populated" ] || { log "populate has not finished; nothing to update yet"; exit 0; }
cg_prepare

PAR="${CLICKGEMS_PARALLEL:-2}"
# A unit is a day across every gem, read through the projection in one stream: cutting it into
# streams by (gem, date) would make each stream read the whole day again.
export CLICKGEMS_READ_STREAMS="${CLICKGEMS_READ_STREAMS:-1}"
CG_SKIP_PARTS="$(cg_cloud --query "SELECT arrayStringConcat(groupArray(concat('''', name, '''')), ',') FROM system.parts
    WHERE database = '$CLOUD_DB' AND table = 'downloads' AND active AND NOT has(projections, 'order_by_time') FORMAT TSVRaw")" \
    || die "could not list the source's parts"
CG_SKIP_PARTS="${CG_SKIP_PARTS:-''}"
log "leaving out the $(grep -o , <<<"$CG_SKIP_PARTS," | wc -l) source parts without the order_by_time projection"
WIN="$STATE_DIR/windows"; mkdir -p "$WIN"

# cg_source_sums <from> <to>: date<TAB>rows per day at the source, from its downloads_per_day.
cg_source_sums() {
    cg_cloud --query "SELECT date, sum(count) FROM \`$CLOUD_DB\`.downloads_per_day
                      WHERE date BETWEEN '$1' AND '$2' GROUP BY date ORDER BY date FORMAT TSV"
}

# cg_load_window <from> <to>: plans, loads and records one window.
cg_load_window() {
    local from="$1" to="$2" w="$WIN/$1_$2" tmp
    # The window's replays measured on rake first and added to the map, so every unit of the window
    # flags the same hours, as populate's units do; a unit's own rows can still add to that.
    if [ ! -e "$w.map" ]; then
        cg_cloud --max_execution_time 7200 --query "$(cg_detect_sql "\`$CLOUD_DB\`.downloads" \
            "gem = '$CG_REPLAY_GEM' AND toDate(timestamp) BETWEEN '$from' AND '$to'")
            ORDER BY hour, factor
            SETTINGS optimize_aggregation_in_order = 1, max_threads = 2, max_block_size = 8192,
                     allow_prefetched_read_pool_for_remote_filesystem = 0 FORMAT TSV" > "$w.map.tmp" \
            || die "could not measure the replays of $from..$to"
        sort -u "$STATE_DIR/replays.tsv" "$w.map.tmp" > "$STATE_DIR/replays.tsv.tmp"
        mv "$STATE_DIR/replays.tsv.tmp" "$STATE_DIR/replays.tsv"
        mv "$w.map.tmp" "$w.map"
        [ ! -s "$w.map" ] || warn "$from..$to has replayed hours: $(tr '\t\n' 'x ' < "$w.map")"
        cg_load_replay_map
    fi
    if [ ! -s "$w.units" ]; then
        d="$from"
        while [[ ! "$d" > "$to" ]]; do printf -- '-\t-\t%s\t%s\n' "$d" "$d"; d="$(date -u -d "$d + 1 day" +%F)"; done > "$w.units.tmp"
        mv "$w.units.tmp" "$w.units"
    fi
    cg_source_sums "$from" "$to" > "$w.sums.tmp" || die "could not read the source's sums of $from..$to"
    cg_run_units "$w.units" "$PAR" "w${from}_" || die "not every unit of $from..$to is done; re-run to continue"
    # Each day against the source's own per-day sums, which its materialized view writes on every
    # insert whatever part the rows end up in: the guard on leaving the old parts out. Those sums are
    # not the raw count on every day - on 12 days before 2026-12-13, ten of them replay days, the raw
    # table holds 57 million more rows than downloads_per_day - so a day that disagrees is counted
    # exactly at the source, through the key and over every part (minutes, not seconds), and only a
    # difference from that count stops the update.
    local d have want exact mismatched
    mismatched="$(ch_query "SELECT d, have, want
        FROM (SELECT d, sum(c) AS have FROM (
                  SELECT date AS d, toUInt64(sum(count)) AS c FROM \`$DB\`.clickgems_downloads_per_day WHERE date BETWEEN '$from' AND '$to' GROUP BY d
                  UNION ALL SELECT toDate(hour), toUInt64(sum(rows_removed)) FROM \`$DB\`.clickgems_downloads_replays WHERE toDate(hour) BETWEEN '$from' AND '$to' GROUP BY 1)
              GROUP BY d) AS h
        FULL JOIN (SELECT toDate(c1) AS d, toUInt64(c2) AS want FROM format(TSV, '$(cat "$w.sums.tmp")')) AS s USING d
        WHERE have != want ORDER BY d FORMAT TSV")" || die "could not compare $from..$to with the source's sums"
    while IFS=$'\t' read -r d have want; do
        [ -n "$d" ] || continue
        exact="$(cg_cloud --max_execution_time 7200 --query "SELECT count() FROM \`$CLOUD_DB\`.downloads WHERE toDate(timestamp) = '$d'")" \
            || die "could not count $d at the source"
        [ "$exact" = "$have" ] || die "$d: $have held + removed, the source has $exact rows ($want in its downloads_per_day)"
        warn "$d: $have held + removed is the source's exact count; its downloads_per_day says $want"
    done <<< "$mismatched"
    mv "$w.sums.tmp" "$w.sums"
}

# cg_drop_window <from> <to>: a window out of every table, its hours out of the replays, its state out.
cg_drop_window() {
    local from="$1" to="$2" t
    for t in $(cg_tables); do
        ch_query "DELETE FROM \`$DB\`.\`$t\` WHERE $(cg_cond_for "$t" - - "$from" "$to") SETTINGS lightweight_deletes_sync = 2" --max_execution_time 0 \
            || die "could not delete $from..$to from $t"
    done
    ch_query "DELETE FROM \`$DB\`.clickgems_downloads_replays WHERE toDate(hour) BETWEEN '$from' AND '$to' SETTINGS lightweight_deletes_sync = 2" \
        || die "could not delete $from..$to from clickgems_downloads_replays"
    rm -f "$STATE_DIR"/units.done.d/"w${from}_"* "$STATE_DIR"/units.removed.d/"w${from}_"* "$STATE_DIR"/units.inserted.d/"w${from}_"* "$STATE_DIR"/units.verified.d/"w${from}_"*
    rm -f "$WIN/${from}_${to}".{sums,units,map}
}

# Recheck the newest windows update has loaded (never populate's: verified as a whole).
for s in $(ls -1 "$WIN"/*.sums 2>/dev/null | sort | tail -n "${CLICKGEMS_RECHECK_WINDOWS:-7}"); do
    b="$(basename "$s" .sums)"; from="${b%_*}"; to="${b#*_}"
    now="$(cg_source_sums "$from" "$to")" || die "could not read the source's sums of $from..$to"
    if [ "$now" != "$(cat "$s")" ]; then
        warn "$from..$to changed at the source since it was loaded ($(diff <(cat "$s") <(echo "$now") | grep '^>' | tr '\n' ' ')); loading it again"
        cg_drop_window "$from" "$to"
        cg_load_window "$from" "$to"
    fi
done

# A window an earlier run did not finish is finished as it was planned: its unit ids are positions
# in its plan, so the same start with a later end would be a different plan under the same ids.
pending="$(state_get pending)"
if [ -n "$pending" ]; then
    from="${pending%_*}"; to="${pending#*_}"
else
    last="$(state_get last_day "$populated")"
    from="$(date -u -d "$last + 1 day" +%F)"
    to="$(date -u -d '2 days ago' +%F)"
fi
if [[ ! "$from" > "$to" ]]; then
    state_set pending "${from}_${to}"
    cg_load_window "$from" "$to"
    state_set last_day "$to"
    state_set pending ""
    log "$from..$to: $(printf "%'d" "$(ch_query "SELECT sum(count) FROM \`$DB\`.clickgems_downloads_per_day WHERE date BETWEEN '$from' AND '$to'")") downloads, $(printf "%'d" "$(ch_query "SELECT sum(rows_removed) FROM \`$DB\`.clickgems_downloads_replays WHERE toDate(hour) BETWEEN '$from' AND '$to'")") replayed rows removed"
fi

cg_check_replays
cg_rebuild_totals
cg_refresh_dumps
log "up to date through $(state_get last_day "$populated")"
