#!/usr/bin/env bash
# runner: inline
# mode: once
# timeout: 24h
# Loads the Parquet files (one per year) from the ClickHouse documentation bucket.
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
ensure_prereqs clickhouse
create_tables
full_load amazon_reviews "SELECT * FROM s3('https://datasets-documentation.s3.eu-west-3.amazonaws.com/amazon_reviews/amazon_reviews_*.snappy.parquet', NOSIGN) SETTINGS max_insert_threads = 16"
log "done: $(table_rows amazon_reviews) rows"
