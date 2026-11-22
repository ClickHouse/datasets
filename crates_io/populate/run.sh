#!/usr/bin/env bash
# runner: inline
# mode: once

# timeout: 24h
# disk: 60G
# Every crate on crates.io at its newest non-yanked version. The same code path the weekly
# update uses, so this exists only to be the first run.
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
source "$DATASET_DIR/lib.sh"
ensure_prereqs clickhouse curl python3
create_tables

crates_run

log "done: $(table_rows crates_io_crates) crates, $(table_rows crates_io_files) files, $(table_rows crates_io_lines) lines"
