#!/usr/bin/env bash
# runner: inline
# mode: once
# timeout: 6h
# Loads the current geo-dvf release - every file data.gouv.fr lists, 610 MB gzipped and 20.1 M
# rows on 2026-11-27 - into dvf and dvf_files, replacing whatever was there.
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
source "$DATASET_DIR/lib.sh"
ensure_prereqs clickhouse python3 curl wget
create_tables
dvf_build force
log "done: $(table_rows dvf) rows, $(ch_query "SELECT sum(mutations) FROM \`$DB\`.dvf_files") sales, $(ch_query "SELECT min(min_date) || ' to ' || max(max_date) FROM \`$DB\`.dvf_files")"
