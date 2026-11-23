#!/usr/bin/env bash
# runner: inline
# mode: once
# timeout: 72h
# Every measurement in OpenAQ's open archive whose licence allows commercial use and
# redistribution: 25.7 million daily files, 3.14 billion rows, since 2006. Safe to interrupt and
# re-run - openaq_files records what landed, and a re-run loads only what it does not hold.
#
#   OPENAQ_JOBS=8             batches loading at once
#   OPENAQ_BATCH_FILES=40000  files per batch
#   OPENAQ_API_KEY            required, in config.env - see lib.sh
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
source "$DATASET_DIR/lib.sh"

# One batch, run by the parent through xargs.
if [ "${1:-}" = "--batch" ]; then
    openaq_load_batch "$2"
    exit $?
fi

ensure_prereqs clickhouse curl
create_tables
openaq_sync "$SCRIPT_PATH"
