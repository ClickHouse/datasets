#!/usr/bin/env bash
# runner: inline
# mode: once
# There is no history to backfill: the tables start with the first daily run of update/run.sh.
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
ensure_prereqs clickhouse
create_tables
exec "$DATASET_DIR/update/run.sh"
