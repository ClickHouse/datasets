#!/usr/bin/env bash
# runner: inline
# mode: once
# timeout: 72h
# disk: 50G
# Phase 2: the in-network rate files of each source's latest edition, one row per negotiated price
# (see lib.sh). Run daily by update/run.sh, after it has collected the indexes; a day with
# nothing new costs a few queries. Its own lock, so a load of days never holds up the
# index collection, whose editions disappear.
#
#   rates/run.sh                                   every pending file
#   rates/run.sh --file <source> <edition> <key>   one file (what xargs runs)
#
# PP_RATE_SOURCES chooses the insurers (default: centene cigna); PP_RATE_LIMIT=<n> loads only the
# first n files, for a smoke test.
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
source "$DATASET_DIR/lib.sh"
ensure_prereqs clickhouse curl python3 gcc

if [ "${1:-}" = --file ]; then
    pp_rate_file "$2" "$3" "$4"
    exit
fi
create_tables
pp_rates_run "$SCRIPT_PATH"
