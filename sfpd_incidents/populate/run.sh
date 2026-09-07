#!/usr/bin/env bash
# runner: inline
# mode: once
# timeout: 6h
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
source "$DATASET_DIR/lib.sh"
ensure_prereqs clickhouse aws wget curl
create_tables
s="$(create_staging sfpd_incidents)"
sfpd_load "$s"
replace_from_staging sfpd_incidents "$s"
log "done: $(table_rows sfpd_incidents) incidents, $(ch_query "SELECT toDate(min(time)) || ' .. ' || toDate(max(time)) FROM \`$DB\`.sfpd_incidents")"
