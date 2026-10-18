#!/usr/bin/env bash
# runner: inline
# mode: once
# timeout: 4h
# The OCR'd DOJ production: one 316 MB JSONL, 203,034 pages. Idempotent - replaced whole.
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
source "$DATASET_DIR/lib.sh"
ensure_prereqs clickhouse curl wget python3
create_tables
src="$WORK_DIR/all_ocr.jsonl"
log "source: $EPSTEIN_REPO at ${EPSTEIN_REVISION:0:12}"
fetch "$(epstein_url)" "$src"
epstein_load "$src"
rm -f "$src"
log "done: $(table_rows epstein_files) pages"
