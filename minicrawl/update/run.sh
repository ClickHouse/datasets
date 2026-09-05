#!/usr/bin/env bash
# runner: machine
# cpu: 16
# memory: 64G
# disk: 200G
# mode: cron
# schedule: 30 0 * * *
# timeout: 22h
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
source "$DATASET_DIR/lib.sh"
ensure_prereqs clickhouse curl parallel
create_tables
crawl_day
