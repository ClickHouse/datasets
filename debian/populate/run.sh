#!/usr/bin/env bash
# runner: inline
# mode: once
# timeout: 48h
# disk: 80G
# Every source package in Debian unstable, read into lines. The same code path the weekly update
# uses, so this exists only to be the first run: it creates the tables and hands over.
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
source "$DATASET_DIR/lib.sh"
ensure_prereqs clickhouse curl python3 xz
create_tables

debian_run

log "done: $(table_rows debian_packages) source packages, $(table_rows debian_files) files, $(table_rows debian_lines) lines"
