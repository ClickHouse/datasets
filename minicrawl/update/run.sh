#!/usr/bin/env bash
# runner: inline
# mode: cron
# schedule: 30 6 * * *
# timeout: 22h
# Copies the days the Cloud crawl has finished since the last run, one staged and verified day at a time.
#
# A day is taken once it is two days old: the crawl of a day runs for most of it and its rows
# keep arriving into the next. The floor is the later of our newest day and the cutoff
# populate pinned, so an update started while populate is still running cannot copy a day that
# populate will copy again.
#
# Reading one day out of the source is affordable for a reason worth knowing: its sort key is
# (domain, date), so a date filter prunes nothing by index, but the PREWHERE on date reads only
# the date column of the old parts and the big columns only of the parts that hold recent
# rows - recent inserts, not yet merged into the 100 GiB parts holding the history.
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
source "$DATASET_DIR/lib.sh"
ensure_prereqs clickhouse
cloud_require
create_tables

cutoff="$(state_get cutoff)"
[ -n "$cutoff" ] || die "no cutoff in $STATE_DIR: populate has not run"
ours="$(ch_query "SELECT max(date) FROM \`$DB\`.minicrawl")"
floor="$cutoff"; [[ "$ours" > "$floor" ]] && floor="$ours"
upper="$(date -u -d '2 days ago' +%F)"

mapfile -t days < <(cloud_client --query "
    SELECT DISTINCT date FROM \`$CLOUD_DB\`.\`$CLOUD_SRC\` WHERE date > '$floor' AND date <= '$upper' ORDER BY date FORMAT TSV")
log "${#days[@]} new days after $floor (up to $upper)"

for d in "${days[@]}"; do
    cond="date = '$d'"
    want="$(cloud_check "$cond")" || die "$d: could not check the source"
    s="$(create_staging minicrawl "minicrawl_staging_${d//-/}")"
    cloud_copy_into "$s" "$cond" || die "$d: the copy failed; $s is rebuilt on the next run"
    got="$(local_check "$s" "$cond")"
    [ "$got" = "$want" ] || die "$d: staged [$got], the source has [$want]; $s is left for inspection"
    append_from_staging minicrawl "$s"
    log "$d: $(printf "%'d" "$(cut -f1 <<<"$got")") pages"
done
