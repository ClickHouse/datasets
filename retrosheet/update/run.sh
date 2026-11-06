#!/usr/bin/env bash
# runner: inline
# mode: cron
# schedule: 0 6 3 * *
# timeout: 2h
# Retrosheet publishes a few times a year, usually after the season and then again as
# volunteers finish corrections, and each release restates the whole history. So an update is
# the same work as a populate: take the current zip and replace every table. Monthly on the
# third is often enough to pick a release up within weeks and rare enough to be polite.
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
source "$DATASET_DIR/lib.sh"
ensure_prereqs clickhouse curl wget unzip python3
create_tables
FETCH_FORCE=1 retrosheet_run
log "done: $(table_rows retrosheet_games) games, $(table_rows retrosheet_plays) plays"
