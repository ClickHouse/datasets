#!/usr/bin/env bash
# runner: inline
# mode: cron
# schedule: 40 16 * * *
# timeout: 4h
# disk: 5G
# CMS re-issues the current year's NADAC file once a week - the catalogue has been showing the
# change on Wednesdays or Thursdays, mid-afternoon UTC. Asking daily costs one catalogue request
# when nothing has changed; when the year's `modified` moves, its 120 MB file is fetched and the
# table is rebuilt from the local copies of all fourteen years.
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
source "$DATASET_DIR/lib.sh"
ensure_prereqs clickhouse curl python3
create_tables

nadac_run "${NADAC_FORCE:-0}"

log "done: $(table_rows nadac) weekly prices"
