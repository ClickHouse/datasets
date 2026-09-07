#!/usr/bin/env bash
# runner: inline
# mode: once
# timeout: 4h
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
source "$DATASET_DIR/lib.sh"
ensure_prereqs clickhouse curl
create_tables
s="$(create_staging companies)"
companies_load "$s"
replace_from_staging companies "$s"
log "done: $(table_rows companies) companies in $(ch_query "SELECT uniqExact(country_code) FROM \`$DB\`.companies") countries"
