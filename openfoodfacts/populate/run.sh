#!/usr/bin/env bash
# runner: inline
# mode: once
# timeout: 6h
# disk: 40G
# One export, one table. The same code path the daily update uses, so this exists only to be the
# first run: it creates the tables and hands over.
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
source "$DATASET_DIR/lib.sh"
ensure_prereqs clickhouse curl wget
create_tables

off_run

log "done: $(table_rows openfoodfacts_products) products"
