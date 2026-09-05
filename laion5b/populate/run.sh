#!/usr/bin/env bash
# runner: inline
# mode: once
# timeout: 48h
# Loads the 10 Parquet files (10 M rows each) of the LAION-5B subset published by ClickHouse.
# Resumable: files whose id range is already present are skipped.
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
ensure_prereqs clickhouse
create_tables
for i in $(seq 1 10); do
    url="https://clickhouse-datasets.s3.amazonaws.com/laion-5b/laion5b_100m_part_${i}_of_10.parquet"
    first_id="$(ch_query "SELECT min(id) FROM s3('$url', NOSIGN)")"
    if [ "$(ch_query "SELECT count() FROM \`$DB\`.laion_5b_100m WHERE id = $first_id")" != 0 ]; then log "part $i already loaded"; continue; fi
    log "loading part $i"
    ch_query "INSERT INTO \`$DB\`.laion_5b_100m SELECT * FROM s3('$url', NOSIGN) SETTINGS max_insert_threads = 8"
done
log "done: $(table_rows laion_5b_100m) rows"
