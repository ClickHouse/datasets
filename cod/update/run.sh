#!/usr/bin/env bash
# runner: inline
# mode: cron
# schedule: 0 4 * * 2
# timeout: 24h
# Weekly, Tuesdays: COD takes new depositions and corrects existing files every day (~5,000 files
# touched between March and November 2026). The update lists the tree (one rsync connection, ~2
# minutes), fetches only the files whose size or mtime differ from the table's, and swaps in the
# table with those replaced and vanished ones dropped. More than COD_FULL_THRESHOLD changes, or a
# full build left unfinished, runs the full build instead.
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
source "$DATASET_DIR/lib.sh"
ensure_prereqs clickhouse rsync python3
create_tables
cod_update
