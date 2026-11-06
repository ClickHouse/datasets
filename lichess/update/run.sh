#!/usr/bin/env bash
# runner: inline
# mode: cron
# schedule: 0 7 8 * *
# timeout: 48h
# Lichess publishes the finished month a few days into the next one. The eighth is comfortably
# after that, and the update is the backfill with nothing left to catch up on: one month, about
# two hours at the rate their server gives.
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
source "$DATASET_DIR/lib.sh"
ensure_prereqs clickhouse curl aria2 zstd gcc
create_tables
lichess_backfill
log "done: $(table_rows lichess_games) games"
