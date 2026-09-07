#!/usr/bin/env bash
# runner: machine
# cpu: 8
# memory: 32G
# disk: 50G
# mode: cron
# schedule: 0 2 5 * *
# timeout: 72h
# HIBP adds breaches continuously and counts only ever go up, so the corpus is refetched whole - there
# is no way to ask the API what changed, and a million requests once a month is polite enough.
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
source "$DATASET_DIR/lib.sh"
ensure_prereqs clickhouse python3
create_tables
s="$(create_staging pwned_passwords)"
for digit in 0 1 2 3 4 5 6 7 8 9 A B C D E F; do
    log "fetching prefixes $digit....."
    pwned_load_chunk "$s" "$digit"
done
replace_from_staging pwned_passwords "$s"
log "done: $(table_rows pwned_passwords) hashes"
