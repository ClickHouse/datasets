#!/usr/bin/env bash
# runner: inline
# mode: once
# timeout: 12h
# Loads TPC-H scale factor 100 (600,037,902 lineitem rows) from the pre-generated files in the ClickHouse datasets bucket.
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
ensure_prereqs clickhouse
create_tables
SF=100
case "$SF" in 1) ext="" ;; 10) ext=".zst" ;; *) ext=".gz" ;; esac
for t in nation region part supplier partsupp customer orders lineitem; do
    full_load "tpch_$t" "SELECT * FROM s3('https://clickhouse-datasets.s3.amazonaws.com/h/$SF/$t.tbl$ext', NOSIGN, CSV)
        SETTINGS format_csv_delimiter = '|', input_format_defaults_for_omitted_fields = 1, input_format_csv_empty_as_default = 1, max_insert_threads = 8"
    log "tpch_$t: $(table_rows "tpch_$t") rows"
done
