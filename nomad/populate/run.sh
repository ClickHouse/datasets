#!/usr/bin/env bash
# runner: inline
# mode: once
# timeout: 48h
# The whole of NOMAD's public entry index (~19.4 M entries, ~1,950 pages of 10,000) in a staging
# table, swapped in when every shard is counted. ~5 h at NOMAD_JOBS=3 if the server keeps its
# single-connection pace; resumable - rerun after a failure and finished shards are kept.
#
#   run.sh                         the full build
#   run.sh --unit <build> <c> <n>  one shard (internal: the parent runs these through xargs)
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
source "$DATASET_DIR/lib.sh"

if [ "${1:-}" = --unit ]; then
    nomad_shard "$3" "${4:-}" "$2"
    exit
fi

ensure_prereqs clickhouse curl python3
create_tables
nomad_run
