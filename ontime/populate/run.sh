#!/usr/bin/env bash
# runner: inline
# mode: once
# timeout: 24h
# Loads the snapshot 1987-2022 from the ClickHouse public datasets bucket; update/run.sh then adds newer months.
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
ensure_prereqs clickhouse
create_tables
if [ "$(table_rows ontime)" = 0 ]; then
    ch_query "INSERT INTO \`$DB\`.ontime SELECT * FROM s3('https://clickhouse-public-datasets.s3.amazonaws.com/ontime/csv_by_year/*.csv.gz', NOSIGN, CSVWithNames) SETTINGS max_insert_threads = 16, input_format_csv_empty_as_default = 1"
fi
log "done: $(table_rows ontime) flights through $(ch_query "SELECT max(FlightDate) FROM \`$DB\`.ontime")"
