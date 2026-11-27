#!/usr/bin/env bash
# runner: inline
# mode: cron
# schedule: 0 4 2 * *
# timeout: 72h
# disk: 300G
# Once a month: the crawl again, and every file fetched again with a conditional GET. Hospitals
# have to update their files at least once a year and many do it monthly, often under a new URL
# with the date in its name; content we already have is recognised by its SHA-256 and not loaded
# twice. This is the populate, run on a new date.
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
source "$DATASET_DIR/lib.sh"
ensure_prereqs clickhouse curl python3 zstd

if [ "${1:-}" = --host ]; then
    hp_load_host "$2"
    exit
fi
create_tables
hp_run "$SCRIPT_PATH"
