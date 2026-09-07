#!/usr/bin/env bash
# runner: inline
# mode: once
# timeout: 2h
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
source "$DATASET_DIR/lib.sh"
ensure_prereqs clickhouse curl jq
create_tables
s="$(create_staging mongodb_samples)"
mongo_load "$s"
replace_from_staging mongodb_samples "$s"
log "done: $(table_rows mongodb_samples) documents across $(ch_query "SELECT uniqExact((database, collection)) FROM \`$DB\`.mongodb_samples") collections"
