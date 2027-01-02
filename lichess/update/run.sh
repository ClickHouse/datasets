#!/usr/bin/env bash
# runner: inline
# mode: cron
# schedule: 0 7 2-12 * *
# timeout: 48h
# Lichess publishes the finished month in the first days of the next one. This looks every day from
# the second to the twelfth, so one bad day costs a day and not a month; once the month is loaded a
# run does nothing. The update is the backfill with nothing left to catch up on: one month, about
# two hours at the rate their server gives.
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
source "$DATASET_DIR/lib.sh"
ensure_prereqs clickhouse curl aria2 zstd gcc
create_tables
lichess_backfill
log "done: $(table_rows lichess_games) games"
