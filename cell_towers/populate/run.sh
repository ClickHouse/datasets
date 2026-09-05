#!/usr/bin/env bash
# runner: inline
# mode: once
# Loads the OpenCelliD snapshot redistributed by ClickHouse (CC BY-SA 4.0).
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
ensure_prereqs clickhouse
create_tables
full_load cell_towers "SELECT * FROM s3('https://datasets-documentation.s3.amazonaws.com/cell_towers/cell_towers.csv.xz', NOSIGN, 'CSVWithNames')"
log "done: $(table_rows cell_towers) rows"
