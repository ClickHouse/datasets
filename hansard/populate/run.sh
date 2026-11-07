#!/usr/bin/env bash
# runner: inline
# mode: once
# timeout: 48h
# Every sitting day of nine parliamentary series: Commons, Lords, Westminster Hall, Holyrood,
# Stormont, and the written answers and statements of each. 52,000 files, about 20 GB.
# Resumable from hansard_files, which also records the scrape version, so a day that Hansard
# later revises is fetched again and nothing else is.
#
#   HANSARD_ONLY="commons lords"   only these chambers
#   HANSARD_LIMIT=20               a random sample of days, for a smoke test
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
source "$DATASET_DIR/lib.sh"

if [ "${1:-}" = "--day" ]; then
    hansard_one "$2" "$3" "$4" "$5" "$6"
    exit $?
fi

ensure_prereqs clickhouse curl python3
create_tables
hansard_backfill "${HANSARD_LIMIT:-0}"
