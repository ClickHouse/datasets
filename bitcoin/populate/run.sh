#!/usr/bin/env bash
# runner: inline
# mode: once
# timeout: 120h
# disk: 1G
# The whole Bitcoin blockchain from AWS Public Blockchain Data, 2009-01-03 to yesterday: 2.0 TiB
# of Parquet read straight from S3 by the writer into four tables - 0.98 million blocks, 1.49
# billion transactions, 3.58 billion inputs and 4.04 billion outputs. Nothing is staged on local
# disk. Safe to interrupt and re-run: bitcoin_days records what landed, an interrupted unit is
# finished or dropped at the start of the next run, and only what is missing is loaded.
#
#   BITCOIN_JOBS=2                 units loading at once
#   BITCOIN_UNIT_BYTES=16000000000 Parquet bytes per unit
#   BITCOIN_THREADS=4              read threads per insert
#   BITCOIN_FROM / BITCOIN_TO / BITCOIN_TABLES   smoke tests only; the default is everything
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
source "$DATASET_DIR/lib.sh"

# One unit, run by the parent through xargs.
if [ "${1:-}" = "--unit" ]; then
    awsbc_load_unit "$2"
    exit $?
fi

ensure_prereqs clickhouse
create_tables
awsbc_sync "$SCRIPT_PATH"

log "done: $(ch_query "SELECT arrayStringConcat(groupArray(name || ' ' || formatReadableQuantity(total_rows)), ', ')
                       FROM system.tables WHERE database = '$DB' AND name IN ('bitcoin_blocks', 'bitcoin_transactions', 'bitcoin_inputs', 'bitcoin_outputs')")"
