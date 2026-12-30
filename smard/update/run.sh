#!/usr/bin/env bash
# runner: inline
# mode: cron
# schedule: 12 * * * *
# timeout: 2h
# Hourly: the last week and the next days of every region, in one insert of what is new or changed.
# Once a day also the current and the previous quarter in full, the capacities and the costs, and
# the 22 quarters that were compared longest ago - so all of history is compared about once a
# month, because the grid operators do correct old numbers.
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
source "$DATASET_DIR/lib.sh"
ensure_prereqs clickhouse python3
create_tables
[ "$(table_rows smard_loaded)" -gt 0 ] || die "nothing is loaded yet; run populate first"

rm -f "$WORK_DIR"/recent-*
from="$(smard_day '7 days ago')"; to="$(smard_day '3 days')"
tr ',' '\n' <<<"$SMARD_REGIONS" | xargs -P "$SMARD_JOBS" -I{} \
    python3 "$DATASET_DIR/fetch.py" smard {} "$from" "$to" "$WORK_DIR/recent-{}.tsv" "$WORK_DIR/recent-{}.ledger"
cat "$WORK_DIR"/recent-*.tsv > "$WORK_DIR/recent-all"
smard_insert smard "$WORK_DIR/recent-all"
log "compared $(wc -l < "$WORK_DIR/recent-all") recent values"

today="$(date -u +%F)"
[ "$(state_get daily)" != "$today" ] || exit 0
smard_load_series
{
    for region in ${SMARD_REGIONS//,/ }; do
        echo "smard_capacity $region 2015-01-01 $(( $(date +%Y) + 1 ))-01-01"
        echo "smard_costs $region 2015-01-01 $(( $(date +%Y) + 1 ))-01-01"
        smard_quarters "$(smard_previous_quarter)" | while read -r a b; do echo "smard $region $a $b"; done
    done
    ch_query "SELECT 'smard', region, period_from, period_to FROM \`$DB\`.smard_loaded FINAL
              WHERE table = 'smard' AND period_from < '$(smard_previous_quarter)'
              GROUP BY region, period_from, period_to ORDER BY min(checked_at) LIMIT 22 FORMAT TSV" | tr '\t' ' '
} > "$WORK_DIR/units.txt"
smard_run_units < "$WORK_DIR/units.txt"
state_set daily "$today"
