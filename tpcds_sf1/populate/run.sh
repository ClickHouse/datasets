#!/usr/bin/env bash
# runner: machine
# cpu: 4
# memory: 16G
# disk: 10G
# mode: once
# timeout: 2h
# Generates TPC-DS at scale factor 1 with DuckDB's tpcds extension and loads the 24 tables.
# See lib/tpcds.sh for why DuckDB rather than tpcds-kit, and why not the pre-generated .dat
# files in the public bucket.
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
source "$REPO_ROOT/lib/tpcds.sh"
ensure_prereqs clickhouse curl tar
create_tables
TPCDS_MEMORY=8GB tpcds_generate 1
# The typed Parquet is worth keeping publicly: it is what this dataset was built from, and it
# is a tenth the size of the .dat the generator used to emit.
r2_upload_dir "$WORK_DIR/parquet" "$(r2_raw_prefix parquet)"
tpcds_load tpcds_sf1
log "done: $(printf "%'d" "$(table_rows tpcds_sf1_store_sales)") store_sales rows"
