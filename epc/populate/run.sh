#!/usr/bin/env bash
# runner: inline
# mode: once
# timeout: 6h
# Loads the EPC register extract from the Source Cooperative mirror - 344 GeoParquet files,
# one per local authority, about 290 MB in total.
#
# ALL OF IT IN ONE QUERY, because at this size there is nothing to gain from doing otherwise:
# the whole set is smaller than a single part of most datasets here, so it goes to a staging
# table and swaps in whole. A partial load is never visible.
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
source "$DATASET_DIR/lib.sh"
ensure_prereqs clickhouse aws
create_tables
epc_rebuild
log "done: $(table_rows epc) certificates across $(ch_query "SELECT uniqExact(local_authority) FROM \`$DB\`.epc") authorities"
