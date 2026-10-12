#!/usr/bin/env bash
# runner: inline
# mode: cron
# schedule: 20 6 * * *
# timeout: 12h
# The RUM Archive publishes a day at a time. The loader skips whatever the ledger already has, so
# a daily run costs one metadata query per feed and then loads only what is new.
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
source "$DATASET_DIR/lib.sh"
ensure_prereqs clickhouse python3
create_tables
exec "$DATASET_DIR/populate/run.sh"
