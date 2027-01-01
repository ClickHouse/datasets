#!/usr/bin/env bash
# runner: inline
# mode: once
# timeout: 6h
# Run it again at any time while the GPU machine is working: it loads what has been transcribed so far.
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
source "$DATASET_DIR/lib.sh"
ensure_prereqs clickhouse python3
create_tables
if [ ! -s "$TALKS_SRC/talks.jsonl" ] || [ "${TALKS_REFRESH:-0}" = 1 ]; then
    mkdir -p "$TALKS_SRC"
    python3 -I "$DATASET_DIR/sources/fetch.py" "$TALKS_SRC" || die "could not list the recordings"
fi
talks_collect
talks_load
# The results took a GPU more than a week; the videos may not stay online for ever.
r2_upload_dir "$TALKS_OUT" "$(r2_raw_prefix out)"
