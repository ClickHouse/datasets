#!/usr/bin/env bash
# runner: inline
# mode: cron
# schedule: 0 7 * * *
# timeout: 12h
# Parliament sits most weekdays and TheyWorkForYou's XML follows within a day or two, so this runs
# daily. The ledger compares version letters as well as dates, which is what picks up a day
# Hansard has gone back and corrected.
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
source "$DATASET_DIR/lib.sh"
if [ "${1:-}" = "--day" ]; then hansard_one "$2" "$3" "$4" "$5" "$6"; exit $?; fi
ensure_prereqs clickhouse curl python3
create_tables
hansard_backfill
