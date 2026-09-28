#!/usr/bin/env bash
# runner: inline
# mode: once
# timeout: 4h
# Both collections, whole. 425 MB to download and about 45 million rows; the download is most of it.
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
source "$DATASET_DIR/lib.sh"
ensure_prereqs clickhouse curl tar unzip
create_tables
stocks_load_symbols stocks_symbols
stocks_load_listings stocks_listings
stocks_load_daily stocks_daily
stocks_load_intraday_symbols stocks_intraday_symbols
stocks_load_intraday stocks_intraday
log "done: $(table_rows stocks_daily) daily prices for $(table_rows stocks_symbols) symbols, $(table_rows stocks_intraday) intraday quotes"
