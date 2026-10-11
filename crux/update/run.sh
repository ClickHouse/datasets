#!/usr/bin/env bash
# runner: inline
# mode: cron
# schedule: 30 4 15 * *
# timeout: 24h
# CrUX publishes a month on the second Tuesday of the following month. The 15th is comfortably
# after the latest that can fall, and the loader skips whatever the ledger already has, so running
# on a fixed day costs one DESCRIBE per missing month and nothing else.
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
source "$DATASET_DIR/lib.sh"
ensure_prereqs clickhouse python3
create_tables
CRUX_MONTHS="${CRUX_MONTHS:-3}" exec "$DATASET_DIR/populate/run.sh"
