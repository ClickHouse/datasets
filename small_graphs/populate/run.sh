#!/usr/bin/env bash
# runner: machine
# cpu: 32
# memory: 64G
# disk: 50G
# mode: once
# timeout: 24h
# Generates every graph on up to eleven vertices with nauty's geng, annotates each with
# seventeen invariants from countg, and loads the lot - 1,031,291,298 rows.
#
#   SG_MAX_N=11  how far to go. 12 is 165 billion graphs and is not a thing to attempt
#   SG_JOBS=16   parallel shards per n
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
source "$DATASET_DIR/lib.sh"
ensure_prereqs clickhouse gcc wget nauty
create_tables

sg_fetch_counts
sg_counts
log "small_graph_counts: $(table_rows small_graph_counts) rows"

sg_build
sg_load
log "done: $(table_rows small_graphs) graphs"
