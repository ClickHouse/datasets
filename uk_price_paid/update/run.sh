#!/usr/bin/env bash
# runner: inline
# mode: cron
# schedule: 0 4 * * 2
# timeout: 6h
# HM Land Registry republishes the complete file monthly (and corrects old transactions); rebuild weekly.
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
source "$DATASET_DIR/lib.sh"
ensure_prereqs clickhouse aws wget
create_tables
ukpp_load
log "done: latest transaction $(ch_query "SELECT max(date) FROM \`$DB\`.uk_price_paid")"
