#!/usr/bin/env bash
# runner: inline
# mode: cron
# schedule: 25 */6 * * *
# Traces are added all day long. Four times a day also bounds how long one that was taken down stays here.
# timeout: 6h
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
source "$DATASET_DIR/lib.sh"
ensure_prereqs clickhouse curl python3
create_tables
ct_run
