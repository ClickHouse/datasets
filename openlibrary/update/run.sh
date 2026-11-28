#!/usr/bin/env bash
# runner: inline
# mode: cron
# schedule: 20 7 * * *
# timeout: 24h
# disk: 30G
# Open Library publishes a dump at the end of each month. This asks every morning and does
# nothing - one HEAD and one metadata request - until there is a dump whose files are not all
# loaded yet. A run that failed part-way resumes the next morning at the first table it did not
# swap in.
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
source "$DATASET_DIR/lib.sh"
ensure_prereqs clickhouse curl aria2 python3
create_tables

ol_run

log "done: $(table_rows openlibrary_editions) editions, $(table_rows openlibrary_works) works, $(table_rows openlibrary_authors) authors"
