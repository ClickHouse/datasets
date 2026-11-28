#!/usr/bin/env bash
# runner: inline
# mode: once
# timeout: 6h
# disk: 5G
# Every NPI ever issued: CMS's newest monthly NPPES bundle (1.1 GB zipped, 12 GB of CSV read
# straight out of the zip) with the weekly bundles published since applied on top. The same code
# path as the daily update, forced, so this exists to be the first run.
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
source "$DATASET_DIR/lib.sh"
ensure_prereqs clickhouse curl unzip
create_tables

nppes_run 1

log "done: $(table_rows nppes_providers) NPIs"
