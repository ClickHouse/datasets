#!/usr/bin/env bash
# runner: machine
# cpu: 8
# memory: 32G
# disk: 100G
# mode: cron
# schedule: 0 4 20 * *
# timeout: 96h
# New packages are deposited every month; published ones do not change, so this only adds what is new.
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
source "$DATASET_DIR/lib.sh"
ensure_prereqs clickhouse curl python3
create_tables
rm -f "$WORK_DIR/index.tsv"
exec "$DATASET_DIR/populate/run.sh"
