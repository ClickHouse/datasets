#!/usr/bin/env bash
# runner: inline
# mode: once
# timeout: 3h
# disk: 5G
# Loads every mineral-deposit database on mrdata.usgs.gov: the MRDS digest (304,632 sites) into
# usgs_mrds, and every table of MRDS's relational dump, ARDF, the USMIN topographic mine symbols
# of every state and eighteen deposit compilations into usgs_mrdata_records - about 6.8 million
# rows from 73 downloads and 430 MB of zips, twenty minutes or so. Staged and swapped, so it is
# safe to run again.
#
# Smoke tests only:
#   MR_SOURCES=a,b    load only these sources (mrds_csv, mrds, ardf, usmin_topo, vms, ...)
#   MR_USMIN_LIMIT=N  only the first N USMIN state downloads
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
source "$DATASET_DIR/lib.sh"
ensure_prereqs clickhouse python3 curl unzip
create_tables
mr_run
log "done: $(table_rows usgs_mrds) MRDS sites, $(table_rows usgs_mrdata_records) records from $(ch_query "SELECT uniqExact(source) FROM \`$DB\`.usgs_mrdata_sources") sources"
