#!/usr/bin/env bash
# runner: inline
# mode: once
# timeout: 12h
# Two gzipped CSVs, 10 GB together, fetched once to disk and read from there. The per-second
# explosion is loaded first: it is the one that takes a while, and getting it out of the way means
# a failure in the 92-column parse does not come after an hour of waiting.
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
source "$DATASET_DIR/lib.sh"
ensure_prereqs clickhouse curl
create_tables
snowset_load_queries snowset_queries
log "queries: $(table_rows snowset_queries)"
snowset_load_seconds snowset_query_seconds
log "done: $(table_rows snowset_queries) queries, $(table_rows snowset_query_seconds) query-seconds"
