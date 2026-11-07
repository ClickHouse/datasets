#!/usr/bin/env bash
# runner: inline
# mode: once
# timeout: 240h
# The catalogue of a million declassified CIA documents, and optionally their OCR.
#
# By default this loads only the index, which takes a couple of minutes. The text is a
# million separate HTTP requests and is a deliberate decision:
#
#   CIA_TEXT=1                 also fetch the OCR, resumable, days
#   CIA_TEXT_LIMIT=500         only this many documents of text
#   CIA_TEXT_JOBS=6            requests in flight; archive.org is a charity
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
source "$DATASET_DIR/lib.sh"

if [ "${1:-}" = "--text" ]; then cia_text_one "$2" "$3"; exit $?; fi

ensure_prereqs clickhouse curl python3
create_tables
cia_load_index
[ "${CIA_TEXT:-0}" = 1 ] && cia_text_backfill "${CIA_TEXT_LIMIT:-0}"
log "done: $(table_rows cia_documents) documents indexed, $(table_rows cia_document_text) with text"
