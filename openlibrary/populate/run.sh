#!/usr/bin/env bash
# runner: inline
# mode: once
# timeout: 24h
# disk: 30G
# The newest monthly dump, every kind. The same code path as the update; this exists to be the
# first run. About 19 GB of downloads, the largest (editions) 12.6 GB, each deleted once loaded.
#
#   OL_KINDS="ratings lists"   only these kinds (smoke tests)
#   OL_DUMP=2026-10-31         a specific dump rather than the newest
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
source "$DATASET_DIR/lib.sh"
ensure_prereqs clickhouse curl aria2 python3
create_tables

ol_run

log "done: $(table_rows openlibrary_editions) editions, $(table_rows openlibrary_works) works, $(table_rows openlibrary_authors) authors"
