#!/usr/bin/env bash
# runner: inline
# mode: cron
# schedule: 30 7 * * *
# timeout: 12h
# disk: 1G
# The same cycle as populate. AWS replaces the previous day's per-block files with one file per
# table around 00:35 UTC; this runs well after, lists the whole archive (a minute), and loads
# every complete day that is new or whose files changed since it was loaded - so a day AWS
# delivers late or rewrites weeks later is picked up by the next run, not lost.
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
