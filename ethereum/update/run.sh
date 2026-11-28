#!/usr/bin/env bash
# runner: inline
# mode: cron
# schedule: 45 7 * * *
# timeout: 12h
# disk: 1G
# The same cycle as populate. AWS writes the previous day's six files between about 01:45 and
# 04:00 UTC; this runs well after, lists the whole archive (a minute), and loads every complete
# day that is new or whose files changed since it was loaded - so a day AWS rewrites, days or a
# year later, is picked up by the next run.
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
source "$DATASET_DIR/lib.sh"

if [ "${1:-}" = "--unit" ]; then
    awsbc_load_unit "$2"
    exit $?
fi

ensure_prereqs clickhouse
create_tables
awsbc_sync "$SCRIPT_PATH"
