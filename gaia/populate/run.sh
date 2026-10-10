#!/usr/bin/env bash
# runner: inline
# mode: once
# timeout: 96h
# The whole of Gaia DR3 gaia_source: 3,386 files, 0.75 TB packed, 1.8 billion stars.
#
#   GAIA_JOBS=6     files to load at once (default 6)
#   GAIA_FILES=50   stop after this many files
#
# The gaia_files ledger makes every run resume where the last one stopped, so this is safe to
# interrupt and safe to bound.
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
source "$DATASET_DIR/lib.sh"

# One file, run by the parent through xargs. Kept here so there is a single definition of what
# loading a file means.
if [ "${1:-}" = "--unit" ]; then
    gaia_load_file "$2" "$3" "$4" "$5"
    exit
fi

ensure_prereqs clickhouse curl python3
create_tables
GAIA_SCRIPT_PATH="$(readlink -f "${BASH_SOURCE[0]}")" gaia_load gaia_source gaia_files
log "done: $(table_rows gaia_source) stars from $(table_rows gaia_files) of 3386 files"
