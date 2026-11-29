#!/usr/bin/env bash
# runner: inline
# mode: once
# timeout: 24h
# disk: 200G
# The first collection: the current edition of every source's tables of contents. There is no
# backfill to do - insurers keep at most a few months of indexes online, and Anthem only the
# current one - so this is the daily update run once, and exists to create the tables.
#
# PP_SOURCES="cigna centene" limits it to those sources, for a smoke test.
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
source "$DATASET_DIR/lib.sh"
ensure_prereqs clickhouse curl python3 zstd
create_tables
pp_run
