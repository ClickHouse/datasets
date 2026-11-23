#!/usr/bin/env bash
# runner: inline
# mode: cron
# schedule: 30 6 * * *
# timeout: 22h
# Copies the days the Cloud crawl has finished since the last run, one verified day at a time.
#
# A day is taken once it is two days old: the crawl of a day runs for most of it and its rows
# keep arriving into the next. The floor is the later of the cutoff populate pinned and the last
# day this script verified, kept in the state dir - never max(date) of the table, because a day
# interrupted halfway would then look loaded and never be finished.
#
# Days insert straight into the table, for the reason populate/run.sh gives (compacting a staged
# unit costs hours of text index rebuilding and buys nothing). A day that holds rows without
# being verified is a day an earlier run broke off, and is cleared first.
#
# Reading one day out of the source is affordable for a reason worth knowing: its sort key is
# (domain, date), so a date filter prunes nothing by index, but the PREWHERE on date reads only
# the date column of the old parts and the big columns only of the parts that hold recent rows.
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
source "$DATASET_DIR/lib.sh"
ensure_prereqs clickhouse
cloud_require
create_tables

cutoff="$(state_get cutoff)"
[ -n "$cutoff" ] || die "no cutoff in $STATE_DIR: populate has not run"
[ "$(find "$STATE_DIR/populate.done.d" -type f 2>/dev/null | wc -l)" = "$(( $(wc -l < "$STATE_DIR/bounds.hex") + 1 ))" ] \
    || die "populate has not finished; the update starts after it"
last="$(state_get last_day "$cutoff")"
[[ "$last" > "$cutoff" ]] || last="$cutoff"
upper="$(date -u -d '2 days ago' +%F)"

mapfile -t days < <(cloud_client --query "
    SELECT DISTINCT date FROM \`$CLOUD_DB\`.\`$CLOUD_SRC\` WHERE date > '$last' AND date <= '$upper' ORDER BY date FORMAT TSV")
log "${#days[@]} new days after $last (up to $upper)"

for d in "${days[@]}"; do
    cond="date = '$d'"
    have="$(ch_query "SELECT count() FROM \`$DB\`.minicrawl WHERE $cond")"
    if [ "${have:-0}" != 0 ]; then
        warn "$d: $have rows left by an interrupted run, clearing them first"
        ch_query "DELETE FROM \`$DB\`.minicrawl WHERE $cond" || die "$d: could not clear the day"
    fi
    want="$(cloud_check "$cond")" || die "$d: could not check the source"
    cloud_copy_into minicrawl "$cond" || die "$d: the copy failed; the next run clears the day and copies it again"
    got="$(local_check minicrawl "$cond")"
    [ "$got" = "$want" ] || die "$d: copied [$got], the source has [$want]; the next run clears the day and copies it again"
    state_set last_day "$d"
    log "$d: $(printf "%'d" "$(cut -f1 <<<"$got")") pages"
done
