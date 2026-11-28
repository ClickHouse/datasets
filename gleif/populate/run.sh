#!/usr/bin/env bash
# runner: inline
# mode: once
# timeout: 4h
# disk: 5G
# The whole GLEIF golden copy - every LEI, every parent relationship, every reporting exception -
# and the ISIN/BIC/MIC/OpenCorporates mapping files: about 650 MB of zips, 20 M rows. The same
# code path as the daily update, forced, so this exists to be the first run.
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
source "$DATASET_DIR/lib.sh"
ensure_prereqs clickhouse curl python3
create_tables

gleif_run 1

log "done: $(table_rows gleif_lei) LEIs, $(table_rows gleif_relationships) relationships, $(table_rows gleif_reporting_exceptions) reporting exceptions, $(table_rows gleif_lei_mappings) identifier mappings"
