#!/usr/bin/env bash
# runner: machine
# cpu: 16
# memory: 64G
# disk: 500G
# mode: cron
# schedule: 0 14 * * *
# timeout: 12h
# Loads every day after max(timestamp) that the archive has published (usually the previous day).
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
source "$DATASET_DIR/lib.sh"
ensure_prereqs clickhouse aws wget curl zstd
create_tables
cd "$WORK_DIR"
sensors_load_days
