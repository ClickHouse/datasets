#!/usr/bin/env bash
# runner: inline
# mode: once
# timeout: 4h
# Two sources, each replaced whole: the OCR'd DOJ production (316 MB JSONL, 203,034 pages) and the House Oversight release (one 106 MB CSV, 25,800 files). A source already in the ledger at its pinned revision is skipped; EPSTEIN_RELOAD=1 loads both again.
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
source "$DATASET_DIR/lib.sh"
ensure_prereqs clickhouse curl wget python3
create_tables

loaded() {  # loaded <repo> <revision> <table>
    [ "${EPSTEIN_RELOAD:-0}" != 1 ] || return 1
    [ "$(table_rows "$3")" != 0 ] || return 1
    [ "$(ch_query "SELECT count() FROM \`$DB\`.epstein_files_sources FINAL WHERE repo = '$1' AND revision = '$2'")" != 0 ]
}

if loaded "$EPSTEIN_REPO" "$EPSTEIN_REVISION" epstein_files; then
    log "epstein_files: already loaded from $EPSTEIN_REPO at ${EPSTEIN_REVISION:0:12}"
else
    src="$WORK_DIR/all_ocr.jsonl"
    log "source: $EPSTEIN_REPO at ${EPSTEIN_REVISION:0:12}"
    fetch "$(epstein_url)" "$src"
    epstein_load "$src"
    rm -f "$src"
fi

if loaded "$EPSTEIN_HO_REPO" "$EPSTEIN_HO_REVISION" epstein_files_house_oversight; then
    log "epstein_files_house_oversight: already loaded from $EPSTEIN_HO_REPO at ${EPSTEIN_HO_REVISION:0:12}"
else
    src="$WORK_DIR/house_oversight.csv"
    log "source: $EPSTEIN_HO_REPO at ${EPSTEIN_HO_REVISION:0:12}"
    fetch "$(epstein_ho_url)" "$src"
    epstein_ho_load "$src"
    rm -f "$src"
fi
log "done: $(table_rows epstein_files) pages, $(table_rows epstein_files_house_oversight) House Oversight files"
