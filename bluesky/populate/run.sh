#!/usr/bin/env bash
# runner: inline
# mode: once
# There is no historical archive of the firehose: the table only grows through the live updater.
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
ensure_prereqs clickhouse
create_tables
log "tables created; start the daemon with: lib/run.sh bluesky update"
