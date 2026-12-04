#!/usr/bin/env bash
# runner: inline
# mode: once
# timeout: 6h
# Loads the UCI Machine Learning Repository's catalogue and twenty of its classic datasets, each
# table replaced whole. Every source is static, so a second run reloads the same data.
#
#   UCI_TABLES='iris adult'   only these (the uci_ prefix left off)
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
source "$DATASET_DIR/lib.sh"
ensure_prereqs clickhouse python3 unzip
create_tables

for t in $UCI_TABLES; do
    "uci_load_$t"
done
log "done: $(ch_query "SELECT count() FROM system.tables WHERE database = '$DB' AND name LIKE 'uci\\_%' AND total_rows > 0") tables loaded"
