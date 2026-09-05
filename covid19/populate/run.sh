#!/usr/bin/env bash
# runner: inline
# mode: once
# Loads the epidemiology table of COVID-19 Open Data (no longer updated since 2022-09-15).
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
ensure_prereqs clickhouse aws wget
create_tables
cd "$WORK_DIR"
fetch "https://storage.googleapis.com/covid19-open-data/v3/epidemiology.csv" epidemiology.csv
r2_upload epidemiology.csv "$(r2_raw_prefix epidemiology.csv)"
full_load_file covid19 epidemiology.csv CSVWithNames --input_format_null_as_default 1
rm -f epidemiology.csv
log "done: $(table_rows covid19) rows"
