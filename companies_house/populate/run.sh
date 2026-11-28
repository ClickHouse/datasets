#!/usr/bin/env bash
# runner: inline
# mode: once
# timeout: 6h
# disk: 25G
# The latest PSC snapshot (2.7 GB zip, a 15 GB JSON-lines file read straight out of it, ~16 M
# records) and the latest monthly company snapshot (470 MB zip, ~5.7 M companies). The same code
# paths as the daily update, forced, so this exists to be the first run.
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
source "$DATASET_DIR/lib.sh"
ensure_prereqs clickhouse curl unzip
create_tables

ch_psc_run 1
ch_company_run 1

log "done: $(table_rows companies_house_companies) companies, $(table_rows companies_house_psc) PSC records"
