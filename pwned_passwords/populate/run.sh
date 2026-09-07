#!/usr/bin/env bash
# runner: machine
# cpu: 8
# memory: 32G
# disk: 50G
# mode: once
# timeout: 72h
# Walks the whole hash space a sixteenth at a time, resuming from what is already in the table.
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
source "$DATASET_DIR/lib.sh"
ensure_prereqs clickhouse python3
create_tables
for digit in 0 1 2 3 4 5 6 7 8 9 A B C D E F; do
    pwned_chunk_loaded "$digit" && continue
    log "fetching prefixes $digit....."
    s="$(create_staging pwned_passwords)"
    pwned_load_chunk "$s" "$digit"
    append_from_staging pwned_passwords "$s"
    log "$digit: $(table_rows pwned_passwords) hashes in total"
done
log "done: $(table_rows pwned_passwords) hashes"
