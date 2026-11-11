#!/usr/bin/env bash
# runner: inline
# mode: once
# timeout: 24h
# Eleven boards, one stream each, straight from archive.org into the writer. Resumes at the
# board it reached; the same code path serves the annual refresh.
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
source "$DATASET_DIR/lib.sh"
ensure_prereqs clickhouse curl gzip tar gcc python3
create_tables

plebs_run

log "done: $(table_rows fourplebs_posts) posts across $(table_rows fourplebs_boards) boards"
