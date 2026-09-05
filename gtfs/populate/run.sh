#!/usr/bin/env bash
# runner: inline
# mode: once
# There is no history: the table grows through the polling daemon (update/run.sh).
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
ensure_prereqs clickhouse
create_tables
log "tables created; start the daemon with: lib/run.sh gtfs update"
