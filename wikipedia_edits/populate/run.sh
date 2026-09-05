#!/usr/bin/env bash
# runner: inline
# mode: once
# The stream has no public archive: the table only grows through the live updater.
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
ensure_prereqs clickhouse
create_tables
log "tables created; start the daemon with: lib/run.sh wikipedia_edits update"
