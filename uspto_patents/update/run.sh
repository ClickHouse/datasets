#!/usr/bin/env bash
# runner: inline
# mode: cron
# schedule: 30 5 * * 1
# timeout: 120h
# disk: 30G
# PatentsView publishes a release a quarter, and each release re-issues every file. Asking weekly
# costs five listing requests when nothing has changed; when a release lands, every table whose
# files changed is rebuilt and swapped in, which for the long-text tables is most of a week. The
# populate and the update share the write lock, so a running rebuild is never started twice.
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
source "$DATASET_DIR/lib.sh"
ensure_prereqs clickhouse curl unzip python3
create_tables

uspto_run

log "done"
