#!/usr/bin/env bash
# runner: inline
# mode: cron
# schedule: 0 3 20 * *
# timeout: 48h
# The Archive adds to the collection as the CIA releases more. The index is rebuilt - it is
# only a couple of minutes - and any newly indexed document that has no text yet is fetched.
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
source "$DATASET_DIR/lib.sh"
if [ "${1:-}" = "--text" ]; then cia_text_one "$2" "$3"; exit $?; fi
ensure_prereqs clickhouse curl python3
create_tables
cia_load_index
[ "${CIA_TEXT:-1}" = 1 ] && cia_text_backfill "${CIA_TEXT_LIMIT:-20000}"
