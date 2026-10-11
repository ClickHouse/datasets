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
# Both counts need FINAL. A catalogue refresh rewrites every book's row, and until those merge
# the table holds one row per book per run - table_rows reported 195,111 for a catalogue of
# 79,580, which reads like a third of the books went missing rather than like pending duplicates.
log "done: $(ch_query "SELECT count() FROM \`$DB\`.gutenberg_books FINAL") catalogued, $(ch_query "SELECT countIf(text != '') FROM \`$DB\`.gutenberg_books FINAL") with text"
