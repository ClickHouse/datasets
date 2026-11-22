#!/usr/bin/env bash
# runner: inline
# mode: once

# timeout: 8h
# disk: 30G
# Every distribution on CPAN, read into lines. The same code path the weekly update uses, so
# this exists only to be the first run: it creates the tables and hands over.
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
source "$DATASET_DIR/lib.sh"
ensure_prereqs clickhouse curl python3
create_tables

cpan_run

log "done: $(table_rows cpan_distributions) distributions, $(table_rows cpan_files) files, $(table_rows cpan_lines) lines"
