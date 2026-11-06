#!/usr/bin/env bash
# runner: inline
# mode: once
# timeout: 720h
# The whole archive, a month at a time, oldest first. 165 months, 2.6 TB to fetch, and about a
# week of wall clock - the limit is lichess's file server, not this end. Safe to interrupt and
# re-run: it resumes at the month after the last one loaded.
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
source "$DATASET_DIR/lib.sh"
ensure_prereqs clickhouse curl aria2 zstd gcc
create_tables
lichess_backfill "${LICHESS_MONTHS:-0}"
log "done: $(table_rows lichess_games) games"
