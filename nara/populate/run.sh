#!/usr/bin/env bash
# runner: inline
# mode: once
# timeout: 48h
# The whole catalogue: 367,000 JSONL objects, 949 GB of nested JSON in NARA's public bucket,
# read directly by the server and flattened on the way in. Resumable from nara_prefixes.
#
#   NARA_JOBS=3      prefixes in flight
#   NARA_LIMIT=5     stop after this many, for a smoke test
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
source "$DATASET_DIR/lib.sh"
if [ "${1:-}" = "--prefix" ]; then nara_one "$2"; exit $?; fi
ensure_prereqs clickhouse aws
create_tables
nara_backfill "${NARA_LIMIT:-0}"
