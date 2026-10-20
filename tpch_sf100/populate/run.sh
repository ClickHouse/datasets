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
    # "${DATASET}_$t", not "tpch_$t": the tables are tpch_sf1_nation and so on, one set per
    # scale factor, and all three scale factors share this script. Asking for tpch_nation got
    # "Table `tpch_nation` doesn't exist" on the first line of the first run.
    full_load "${DATASET}_$t" "SELECT * FROM s3('https://clickhouse-datasets.s3.amazonaws.com/h/$SF/$t.tbl$ext', NOSIGN, CSV)
        SETTINGS format_csv_delimiter = '|', input_format_defaults_for_omitted_fields = 1, input_format_csv_empty_as_default = 1, max_insert_threads = 8"
    log "${DATASET}_$t: $(table_rows "${DATASET}_$t") rows"
done
