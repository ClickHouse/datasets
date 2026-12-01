#!/usr/bin/env bash
# runner: inline
# mode: once
# timeout: 48h
# disk: 60G
# Every binary package of Debian unstable for amd64, every file in it. The same code path the
# weekly update uses, so this exists only to be the first run: it creates the tables and hands
# over. Resumable - a run that dies keeps its staging table and its pinned index, and the next
# run carries on from the first chunk without a marker.
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
source "$DATASET_DIR/lib.sh"
ensure_prereqs clickhouse curl python3 xz bzip2
create_tables

debian_binary_run

log "done: $(table_rows debian_binary_packages) binary packages, $(table_rows debian_binary_files) entries"
