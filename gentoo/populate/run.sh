#!/usr/bin/env bash
# runner: inline
# mode: once
# timeout: 2h
# disk: 5G
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
source "$DATASET_DIR/lib.sh"
ensure_prereqs clickhouse curl python3
create_tables

gentoo_run

log "done: $(table_rows gentoo_packages) packages, $(table_rows gentoo_lines) lines"
