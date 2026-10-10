#!/usr/bin/env bash
# runner: inline
# mode: cron
# schedule: 0 4 * * 2
# timeout: 24h
# Weekly. Gutenberg adds a few dozen books a week and recounts downloads daily; the catalogue is
# replaced each run and only books whose text is missing are fetched, so most runs move little.
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
source "$DATASET_DIR/lib.sh"
ensure_prereqs clickhouse curl python3 rsync tar
create_tables
gutenberg_load_books gutenberg_books
gutenberg_load_text gutenberg_books
log "done: $(table_rows gutenberg_books) catalogued, $(ch_query "SELECT countIf(text != '') FROM \`$DB\`.gutenberg_books FINAL") with text"
