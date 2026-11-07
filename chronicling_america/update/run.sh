#!/usr/bin/env bash
# runner: inline
# mode: cron
# schedule: 0 4 7 * *
# timeout: 72h
# The National Digital Newspaper Program adds batches as state partners finish digitising, a
# few times a year. The ledger means an update is the backfill with almost nothing to do:
# list the archive, subtract what is loaded, fetch the difference.
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
source "$DATASET_DIR/lib.sh"
if [ "${1:-}" = "--batch" ]; then ca_one "$2"; exit $?; fi
ensure_prereqs clickhouse curl python3 lbzip2
create_tables
ca_backfill
