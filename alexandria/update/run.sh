#!/usr/bin/env bash
# runner: inline
# mode: cron
# schedule: 40 5 3 * *
# timeout: 12h
# Monthly, on the 3rd. Alexandria publishes whole releases - a new PBE directory every half year
# or so, the other sets far less often - so this lists the five download directories and compares
# names, sizes and modification times with the ledger. Unchanged (the usual case) costs six HTTP
# requests; anything different rebuilds both tables from scratch.
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
source "$DATASET_DIR/lib.sh"
ensure_prereqs clickhouse curl python3
create_tables

alex_run "${ALEX_FORCE:-0}"
