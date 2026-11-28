#!/usr/bin/env bash
# runner: inline
# mode: once
# timeout: 6h
# Everything Radio Browser publishes that can be had in bulk: today's snapshot of all ~54,000
# stations, every backup file the site still keeps (about 90 days of them, 5.5 MB each), every
# station version since 2026-01-14, the last 24 hours of clicks and the last 14 days of checks.
# About 150 requests and 750 MB down, twenty minutes or so, most of it the 90 backup files.
#
# This is the same work the updater does, and it is safe to run again: a day or a backup file
# already in its table is skipped, and the three logs are Replacing on their uuids.
#
# Smoke tests only:
#   RB_MAX_PAGES=N      stop each paged endpoint after N pages of 10,000
#   RB_BACKUPS_LIMIT=N  load only the oldest N pending backup files
#   RB_FORCE_DAILY=1    fetch the checks again even if today's are in the ledger
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
source "$DATASET_DIR/lib.sh"
ensure_prereqs clickhouse curl python3
create_tables
rb_run
log "done: $(table_rows radio_browser_stations) station-days, $(table_rows radio_browser_backups) backup rows, $(table_rows radio_browser_clicks) clicks"
