#!/usr/bin/env bash
# runner: inline
# cpu: 16
# memory: 64G
# disk: 40G
# mode: once
# timeout: 72h
# Generates TPC-H at scale factor 1000 with DuckDB and loads the 8 tables.
#
# Generated rather than fetched because the pre-generated .tbl in the ClickHouse bucket stops at
# scale 100. In 100 slices, so that a terabyte of benchmark never exists on disk at once: each
# slice is about 60 M lineitem rows and a couple of gigabytes of Parquet, loaded and deleted
# before the next one is made. See lib/tpch.sh.
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
source "$REPO_ROOT/lib/tpch.sh"
ensure_prereqs clickhouse curl tar
create_tables
cd "$WORK_DIR"
tpch_generate_load 1000 tpch_sf1000 "${TPCH_CHILDREN:-100}"
log "done: $(printf "%'d" "$(table_rows tpch_sf1000_lineitem)") lineitem rows"
