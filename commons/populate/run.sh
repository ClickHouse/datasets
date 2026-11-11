#!/usr/bin/env bash
# runner: inline
# mode: once
# timeout: 48h
# The MediaWiki tables first - they are the hub every other table joins to - then the
# structured data. The same code path as the monthly update.
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
source "$DATASET_DIR/lib.sh"
ensure_prereqs clickhouse curl lbzip2 python3
create_tables

commons_run

log "done: $(table_rows commons_files) files, $(table_rows commons_pages) pages,"
log "      $(table_rows commons_categories) category memberships, $(table_rows commons_usage) uses,"
log "      $(table_rows commons_statements) structured statements"
