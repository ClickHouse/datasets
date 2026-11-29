#!/usr/bin/env bash
# runner: inline
# mode: cron
# schedule: 0 2 3 * *
# timeout: 48h
# Monthly full rebuild: entries are added, re-processed and deleted continuously, and only a full
# pass sees a deletion. The rebuild is the populate (same staging table, same resumable ledger),
# so a build that a failed populate left behind is finished here rather than started again.
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
source "$DATASET_DIR/lib.sh"
ensure_prereqs clickhouse curl python3
create_tables
nomad_run
