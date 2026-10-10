#!/usr/bin/env bash
# runner: inline
# mode: once
# timeout: 48h
# The catalogue, then the texts. About 40 GB of plain text over one rsync connection at a time.
#
#   GUTENBERG_BOOKS=1000   stop after this many books of text
#   GUTENBERG_BATCH=500    books per rsync invocation
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
source "$DATASET_DIR/lib.sh"
ensure_prereqs clickhouse curl python3 rsync tar
create_tables
gutenberg_load_books gutenberg_books
gutenberg_load_text gutenberg_books
log "done: $(table_rows gutenberg_books) catalogued, $(ch_query "SELECT countIf(text != '') FROM \`$DB\`.gutenberg_books FINAL") with text"
