#!/usr/bin/env bash
# runner: inline
# mode: once
# timeout: 30m
# Reads the repository into the website's metadata tables. Cheap and idempotent: run it after any
# commit that changes a README, a query or site/tags.tsv.
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
source "$DATASET_DIR/lib.sh"
ensure_prereqs clickhouse python3
create_tables
site_refresh datasets site_datasets
site_refresh queries  site_queries
site_refresh tables   site_tables
site_load_assets
log "done: $(table_rows site_datasets) datasets, $(table_rows site_tables) tables, $(table_rows site_queries) example queries"
