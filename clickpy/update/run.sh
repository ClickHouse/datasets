#!/usr/bin/env bash
# runner: inline
# mode: cron
# schedule: 0 9 * * *
# timeout: 22h
# Copies the days ClickPy has loaded since the last run, each split into project ranges loaded like populate's units, rebuilds the totals, and replaces projects, countries and the repository links.
#
# A day is taken once it is two days old. ClickPy loads the previous day from ~02:10 UTC through a
# queue of Parquet files, and nothing at the source says when the last file of a day is in; two
# days is a margin, not a guarantee, and the monitor compares the newest days with the source.
#
# The floor is the later of populate's cutoff and the last day this script finished, from the
# state dir - never max(date) of the table, which a day broken off halfway would advance.
#
# A day is ~6 billion rows, so it is cut into project ranges of about CLICKPY_UNIT_ROWS rows from
# the source's per-day counts, and each range goes through the same staged, verified load as
# populate's units (lib.sh, cp_load_unit). The plan of a day is cached so that a re-run means the
# same ranges by the same ids.
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
source "$DATASET_DIR/lib.sh"
ensure_prereqs clickhouse
cloud_require
create_tables
cp_prepare

TARGET="${CLICKPY_UNIT_ROWS:-2000000000}"
PAR="${CLICKPY_PARALLEL:-3}"

populated="$(state_get populated)"
[ -n "$populated" ] || die "populate has not finished; the update starts after it"
last="$(state_get last_day "$populated")"
[[ "$last" > "$populated" ]] || last="$populated"
upper="$(date -u -d '2 days ago' +%F)"

mapfile -t days < <(cp_cloud --query "
    SELECT DISTINCT date FROM \`$CLOUD_DB\`.pypi_downloads_per_day
    WHERE date > '$last' AND date <= '$upper' ORDER BY date FORMAT TSV")
log "${#days[@]} new days after $last (up to $upper)"

for d in "${days[@]}"; do
    plan="$STATE_DIR/days/$d.tsv"
    if [ ! -s "$plan" ]; then
        mkdir -p "$STATE_DIR/days"
        cp_cloud --query "
            SELECT hex(project), sum(count) FROM \`$CLOUD_DB\`.pypi_downloads_per_day
            WHERE date = '$d' GROUP BY project ORDER BY project FORMAT TSV" \
            | cp_pack "$TARGET" "$d" "$d" > "$plan.tmp" || die "$d: could not plan the day"
        # No project reaches a target this size in one day (boto3: ~150 M), so nothing is BIG; if
        # one ever does it still loads, as a range of one project and one day.
        sed -i 's/^BIG\t\([0-9A-F]*\)\t/\1\t\100\t/' "$plan.tmp"
        mv "$plan.tmp" "$plan"
    fi
    id="d${d//-/}_"
    cp_run_units "$plan" "$PAR" "$id" || die "$d: not every range is done; the next run finishes the day"
    got="$(ch_query "SELECT sum(count) FROM \`$DB\`.clickpy_pypi_downloads_per_day WHERE date = '$d'")"
    state_set last_day "$d"
    log "$d: $(printf "%'d" "$got") downloads in $(wc -l < "$plan") ranges"
done

# Did a day change at the source after it was copied? Late files, or ClickPy's own day-fix.sh,
# which deletes a bad day and loads it again. The newest seven days held here are counted at the
# source again (one GROUP BY, ~50 s on 4 threads) and compared with ours. A changed day is not
# reloaded automatically: removing a day means a mutation over every part of fifteen tables
# ordered by project. It is written down for the monitor to report.
last="$(state_get last_day "$populated")"
from="$(date -u -d "$last - 6 days" +%F)"
src="$(cp_cloud --query "SELECT date, count() FROM \`$CLOUD_DB\`.pypi WHERE date >= '$from' AND date <= '$last' GROUP BY date ORDER BY date FORMAT TSV")" \
    || die "could not count the recent days at the source"
ours="$(ch_query "SELECT date, sum(count) FROM \`$DB\`.clickpy_pypi_downloads_per_day WHERE date >= '$from' AND date <= '$last' GROUP BY date ORDER BY date FORMAT TSV")"
changed="$(join -t $'\t' -a 1 -e 0 -o 0,1.2,2.2 <(echo "$src") <(echo "$ours") | awk -F'\t' '$2 != $3 { print $1 " source " $2 " here " $3 }')"
state_set changed_days "$changed"
[ -z "$changed" ] || warn "days that changed at the source after they were copied: $(tr '\n' ';' <<<"$changed")"

cp_rebuild_totals
cp_refresh_small
