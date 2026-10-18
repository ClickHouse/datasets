#!/usr/bin/env bash
# runner: inline
# mode: once
# timeout: 6h
# The whole corpus: one 423 MB tarball, 517,401 messages. Idempotent - the table is replaced.
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
source "$DATASET_DIR/lib.sh"
ensure_prereqs clickhouse curl wget python3
create_tables
tar="$WORK_DIR/$(basename "$ENRON_URL")"
fetch "$ENRON_URL" "$tar"
enron_load "$tar"
rm -f "$tar"
log "done: $(table_rows enron_emails) messages"
