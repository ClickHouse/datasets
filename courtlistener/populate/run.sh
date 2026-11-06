#!/usr/bin/env bash
# runner: inline
# mode: once
# timeout: 12h
# The whole quarterly snapshot: six tables, 61 GB of bz2 down, about two hours.
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
source "$DATASET_DIR/lib.sh"
ensure_prereqs clickhouse curl wget python3 gcc lbzip2
create_tables
courtlistener_load
log "done: $(table_rows courtlistener_opinions) opinions, $(table_rows courtlistener_citation_map) citations between them"
