#!/usr/bin/env bash
# runner: inline
# mode: once
# timeout: 24h
# Backfills all days from the S3 mirror (Parquet, 2019-02-18 onwards), then the daily updater continues.
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
source "$DATASET_DIR/lib.sh"
ensure_prereqs clickhouse
create_tables
if [ "$(table_rows tranco)" = 0 ]; then
    full_load tranco "SELECT parseDateTimeBestEffort(extract(_file, '\\d{8}'))::Date AS date, rank, domain FROM s3('$TRANCO_MIRROR/*.parquet', NOSIGN) SETTINGS max_insert_threads = 8"
fi
log "done: $(table_rows tranco) rows, latest $(ch_query "SELECT max(date) FROM \`$DB\`.tranco")"
