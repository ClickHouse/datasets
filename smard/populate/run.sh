#!/usr/bin/env bash
# runner: inline
# mode: once
# timeout: 12h
# Everything SMARD has: every region and quarter since 2015, about 4,000 requests, an hour and a
# half. Safe to interrupt and to repeat: units in the ledger are skipped, and loading one twice
# inserts nothing.
#
#   SMARD_REGIONS=50Hertz SMARD_FROM=2024-01-01   narrow it down, for a smoke test
#   SMARD_REDO=1                                  ignore the ledger and compare everything again
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
source "$DATASET_DIR/lib.sh"

if [ "${1:-}" = --unit ]; then
    smard_unit "$2" "$3" "$4" "$5" || exit 255
    exit 0
fi

ensure_prereqs clickhouse python3
create_tables
smard_load_series

ledger="$WORK_DIR/ledger.txt"; : > "$ledger"
[ "${SMARD_REDO:-0}" = 1 ] || ch_query "SELECT DISTINCT table, region, period_from FROM \`$DB\`.smard_loaded FORMAT TSV" > "$ledger"
for region in ${SMARD_REGIONS//,/ }; do
    # Creos and LU have no costs, DE-LU and DE-AT-LU neither: fetch.py then has nothing to ask for.
    echo "smard_capacity $region 2015-01-01 $(( $(date +%Y) + 1 ))-01-01"
    echo "smard_costs $region 2015-01-01 $(( $(date +%Y) + 1 ))-01-01"
    smard_quarters | while read -r from to; do echo "smard $region $from $to"; done
done | awk -v ledger="$ledger" '
    BEGIN { while ((getline line < ledger) > 0) { gsub(/\t/, " ", line); have[line] = 1 } }
    !(($1 " " $2 " " $3) in have)' > "$WORK_DIR/units.txt"

log "$(wc -l < "$WORK_DIR/units.txt") unit(s) to load"
smard_run_units < "$WORK_DIR/units.txt"
log "done: $(table_rows smard) rows"
