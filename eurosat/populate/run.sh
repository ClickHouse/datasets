#!/usr/bin/env bash
# runner: inline
# mode: once
# timeout: 6h
# Loads EuroSAT - 27,000 labelled Sentinel-2 patches with the imagery in the row - from the
# Source Cooperative mirror, one land-use class at a time.
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
source "$DATASET_DIR/lib.sh"
ensure_prereqs clickhouse
create_tables

for l in $EUROSAT_LABELS; do
    [ "$(eurosat_rows "$l")" != 0 ] && continue
    eurosat_load_label "$l" || warn "$l: not loaded"
done
log "done: $(table_rows eurosat) patches across $(ch_query "SELECT uniqExact(label) FROM \`$DB\`.eurosat") classes"
