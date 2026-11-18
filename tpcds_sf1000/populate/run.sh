#!/usr/bin/env bash
# runner: inline
# cpu: 16
# memory: 128G
# disk: 10G
# mode: once
# timeout: 72h
# Loads TPC-DS at scale factor 1000 from ClickHouse's public bucket: 656 files, 911 GiB of
# pipe-delimited .dat, streamed rather than downloaded.
#
# Fetched where sf1, sf10 and sf100 are generated with DuckDB, and the reason is disk. dsdgen
# in the DuckDB extension takes no `children`/`step` arguments - unlike its tpch counterpart -
# so scale 1000 can only be generated in one piece, which would want roughly 290 GB for the
# DuckDB database plus 260 GB of Parquet beside it. This machine has about 500 GB free.
#
# The bucket's scale_1 is not trustworthy - its store_sales is 2,878,334 rows where the
# specification says 2,880,404, and it carries oddities like utf8_store and a stray tpcds.tar -
# so it is worth saying why scale_1000 is. Its dimension tables match the specification exactly
# where they are small enough to check cheaply: date_dim 73,049, income_band 20, ship_mode 20,
# and call_center 42, which is the right value for this scale on the 6/24/30/42 progression that
# our own DuckDB-generated sf1, sf10 and sf100 follow. The monitor checks the fact tables after
# the load, which is the only way to check those at all.
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
ensure_prereqs clickhouse
create_tables
BASE="https://clickhouse-datasets.s3.amazonaws.com/ds/scale_1000"

for f in "$DATASET_DIR"/tpcds_sf1000_*.sql; do
    t="$(basename "$f" .sql)"; src="${t#tpcds_sf1000_}"
    [ "$(table_rows "$t")" = 0 ] || { log "$t: already loaded"; continue; }
    # Every table was written by a -parallel 64 run, so even the small ones are <table>_1_64.dat
    # rather than <table>.dat; the range tolerates the children that do not exist. It has to be
    # the numeric range and not `*`: `customer_*_64.dat` would also swallow customer_address and
    # customer_demographics, which is six million rows landing in the wrong table in silence.
    glob="${src}_{1..64}_64.dat"
    # Structure from the target table, and no throwaway column: these files have NO trailing
    # delimiter, unlike the SSB files in the other bucket and unlike dsdgen's usual output. A
    # spare column here costs "Line feed found where delimiter (|) is expected". arraySort inside
    # the aggregate because groupArray takes its input in thread order, and a shuffled structure
    # would read each field into the wrong column.
    struct="$(ch_query "SELECT arrayStringConcat(arrayMap(x -> x.2,
                  arraySort(x -> x.1, groupArray((position, name || ' ' || type)))), ', ')
              FROM system.columns WHERE database = '$DB' AND table = '$t'")"
    log "loading $t from $glob"
    full_load "$t" "SELECT *
        FROM s3('$BASE/$glob', NOSIGN, CSV, '$struct')
        SETTINGS format_csv_delimiter = '|', input_format_defaults_for_omitted_fields = 1,
                 input_format_csv_empty_as_default = 1, max_insert_threads = 16"
    log "$t: $(printf "%'d" "$(table_rows "$t")") rows"
done
log "done: $(printf "%'d" "$(table_rows tpcds_sf1000_store_sales)") store_sales rows"
