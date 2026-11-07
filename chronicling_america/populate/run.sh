#!/usr/bin/env bash
# runner: inline
# mode: once
# timeout: 72h
# The whole OCR archive: 3,064 batches, about 2.7 TB down for roughly 70 GB of text, four or
# five hours at the rate the Library of Congress serves. Safe to interrupt; the ledger
# (chronicling_america_batches) is what a re-run resumes from.
#
#   CA_JOBS=2        batches in flight; do not raise it much, this is a public institution
#   CA_LIMIT=10      stop after this many batches, for a smoke test
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
source "$DATASET_DIR/lib.sh"

# One batch, invoked by xargs from the parent run.
if [ "${1:-}" = "--batch" ]; then
    ca_one "$2"
    exit $?
fi

ensure_prereqs clickhouse curl python3 lbzip2
create_tables
ca_backfill "${CA_LIMIT:-0}"
