#!/usr/bin/env bash
# runner: inline
# mode: cron
# schedule: 52 * * * *
# Hourly. The repository collects new results at 7 and 37 minutes past the hour. An hour with no new
# result does not touch the table.
# timeout: 1h
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
source "$DATASET_DIR/lib.sh"
ensure_prereqs clickhouse git python3
create_tables
clickbench_run
