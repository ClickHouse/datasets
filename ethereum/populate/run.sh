#!/usr/bin/env bash
# runner: inline
# mode: once
# timeout: 360h
# disk: 1G
# The whole Ethereum mainnet from AWS Public Blockchain Data, 2015-07-30 to yesterday: 7.1 TiB of
# Parquet read straight from S3 by the writer into six tables - 26.5 million blocks, 3.88 billion
# transactions, 7.97 billion logs, 4.23 billion token transfers, 19.5 billion traces and 110
# million contracts. Nothing is staged on local disk. Safe to interrupt and re-run:
# ethereum_days records what landed, an interrupted unit is finished or dropped at the start of
# the next run, and only what is missing is loaded.
#
#   ETHEREUM_JOBS=2                 units loading at once
#   ETHEREUM_UNIT_BYTES=16000000000 Parquet bytes per unit
#   ETHEREUM_THREADS=4              read threads per insert
#   ETHEREUM_TABLES="ethereum_blocks ..."  load some tables first (all of them by default)
#   ETHEREUM_FROM / ETHEREUM_TO     smoke tests only; the default is everything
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
                       FROM system.tables WHERE database = '$DB' AND name LIKE 'ethereum\\\\_%' AND name NOT LIKE '%\\\\_stage\\\\_%'")"
