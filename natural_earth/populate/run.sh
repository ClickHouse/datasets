#!/usr/bin/env bash
# runner: inline
# mode: once
# timeout: 12h
# disk: 10G
# Loads all 206 Natural Earth vector layers, at all three scales, into one table plus a catalogue.
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
source "$DATASET_DIR/lib.sh"
ensure_prereqs clickhouse python3 curl wget
create_tables
cd "$WORK_DIR"
# Staged and swapped at the end: the layers are one dataset and a reader should not see half of
# them. 1.1 GiB of source, so this is cheap.
sf="$(create_staging natural_earth)"
scat="$(create_staging natural_earth_layers)"
ne_load_all "$sf" "$scat"
replace_from_staging natural_earth "$sf"
replace_from_staging natural_earth_layers "$scat"
log "done: $(printf "%'d" "$(table_rows natural_earth)") features in $(table_rows natural_earth_layers) layers"
