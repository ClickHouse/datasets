#!/usr/bin/env bash
# runner: inline
# mode: cron
# schedule: 12 * * * *
# timeout: 12h
# Hourly: the entries the crawler has fetched since the last window, whatever their age, up to half an hour ago; and the tree heads of the logs. Runs beside the backfill (history/run.sh).
#
# A window is an hour of timestamp_fetched, or less at the end. The crawler sets that column before it
# inserts, so a window is loaded only once it is half an hour old, and the windows of the last two
# days are counted again on every run: one that has grown gets the entries that came late.
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
source "$DATASET_DIR/lib.sh"
ensure_prereqs clickhouse
cloud_require
create_tables
ct_prepare
rc=0
ct_small || rc=1

L="\`$DB\`.certificate_transparency_loads"
window_cond() { printf "timestamp_fetched >= toDateTime64(%d, 3, 'UTC') AND timestamp_fetched < toDateTime64(%d, 3, 'UTC')" "$1" "$2"; }

next="$(ch_query "SELECT toUnixTimestamp(max(to)) FROM $L WHERE kind = 'update'")" || die "could not read the ledger"
if [ "$next" = 0 ]; then
    cutoff="$(ct_cutoff)"; [ -n "$cutoff" ] || die "no cutoff"
    next="$(date -u -d "$cutoff" +%s)"
fi
end=$(( ($(date -u +%s) - 1800) / 600 * 600 ))
while [ "$next" -lt "$end" ]; do
    to=$(( (next / 3600 + 1) * 3600 )); [ "$to" -le "$end" ] || to="$end"
    c="$(window_cond "$next" "$to")"
    ct_load_unit_retrying update "$next" "$to" "$c" "$c" timestamp_fetched \
        || die "the window from $(date -u -d "@$next" '+%F %H:%M') did not load; the next run starts from it"
    next="$to"
done

# Late rows. Counting reads one column. Fewer rows than recorded is normal: the source removes
# entries read twice when it merges.
recheck() {
    local a b rows now c id
    while IFS=$'\t' read -r a b rows <&3; do
        c="$(window_cond "$a" "$b")"
        now="$(ct_cloud --query "SELECT count() FROM \`$CLOUD_DB\`.certificate_log WHERE $c")" || return 1
        [ "$now" -gt "$rows" ] || continue
        id="late_$(date -u -d "@$a" +%Y%m%d%H%M)"
        warn "the window from $(date -u -d "@$a" '+%F %H:%M') has grown from $rows to $now rows; adding what is missing"
        ct_stage "$id" "$c" "$now" timestamp_fetched "$a" "$b" && ct_insert_missing "$id" "$c" && ct_domains "$id" \
            && ch_query "INSERT INTO $L SELECT 'update', $a, $b, $now, count(), now() FROM \`$CT_WORK_DB\`.\`$id\`" \
            && ch_query "DROP TABLE IF EXISTS \`$CT_WORK_DB\`.\`$id\` SYNC $DROP_LIMITS" || return 1
    done 3< <(ch_query "SELECT toUnixTimestamp(from), toUnixTimestamp(to), source_rows FROM $L FINAL
                        WHERE kind = 'update' AND from > now() - INTERVAL 2 DAY ORDER BY from FORMAT TSV")
}
recheck || { warn "could not recheck the recent windows"; rc=1; }
log "up to date through $(date -u -d "@$next" '+%F %H:%M')"
exit $rc
