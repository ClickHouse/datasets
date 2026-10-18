#!/usr/bin/env bash
# runner: inline
# mode: once
# timeout: 2h
# The whole WDI archive: one 283 MB zip, six CSVs, four tables, about nine million observations.
# Runs in a few minutes and is idempotent - every table is replaced whole, so running it twice
# leaves exactly what running it once did.
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
source "$DATASET_DIR/lib.sh"
ensure_prereqs clickhouse curl unzip python3
create_tables
zip="$WORK_DIR/WDI_CSV.zip"
dir="$WORK_DIR/wdi"
fetch "$WDI_URL" "$zip"
wdi_unpack "$zip" "$dir"
wdi_load "$dir"
rm -rf "$dir" "$zip"
log "done: $(table_rows world_bank_wdi) observations, $(table_rows world_bank_wdi_series) indicators, $(table_rows world_bank_wdi_countries) economies"
