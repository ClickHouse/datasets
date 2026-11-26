#!/usr/bin/env bash
# runner: inline
# mode: cron
# schedule: 30 9 * * *
# timeout: 6h
# disk: 40G
# Open Food Facts rebuilds the export overnight - it has been landing around 05:40 UTC - so this
# asks mid-morning and does nothing unless the ETag has changed. One HEAD when there is nothing
# new; 14 GB when there is.
#
# The whole table is replaced. Products leave the database - duplicates merged, spam removed -
# so appending would keep rows Open Food Facts itself no longer has.
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
source "$DATASET_DIR/lib.sh"
ensure_prereqs clickhouse curl wget
create_tables

off_run

log "done: $(table_rows openfoodfacts_products) products"
