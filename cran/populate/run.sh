#!/usr/bin/env bash
# runner: inline
# mode: once
# timeout: 12h
# disk: 40G
# Every package on CRAN, read into lines. The same code path the weekly update uses, so this
# exists only to be the first run: it creates the tables and hands over.
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
source "$DATASET_DIR/lib.sh"
ensure_prereqs clickhouse curl python3
create_tables

cran_run

log "done: $(table_rows cran_packages) packages, $(table_rows cran_files) files, $(table_rows cran_lines) lines"
