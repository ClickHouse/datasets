#!/usr/bin/env bash
# runner: inline
# mode: cron
# schedule: 50 5 * * 1
# Weekly; the source commits about once a month, and a week with no new commit does nothing.
# timeout: 1h
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
source "$DATASET_DIR/lib.sh"
ensure_prereqs clickhouse git python3
create_tables
hackerone_run
