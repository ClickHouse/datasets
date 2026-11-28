#!/usr/bin/env bash
# runner: inline
# mode: once
# timeout: 48h
# The whole of TVmaze: every show in the update index, about 92,000, two requests each at 2 a
# second - about 27 hours at the 1.05 s a show measured - and then the normalised tables built
# from them. Safe to interrupt and run again: shows are inserted in batches of 500 into a
# ReplacingMergeTree, and a re-run fetches only the shows that are not there yet (or changed
# since). The same code as the update; the first run is simply the one with everything pending.
#
#   TVMAZE_LIMIT=200       smoke test: fetch only the first 200 pending shows
#   TVMAZE_RPS=2           requests per second
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
source "$DATASET_DIR/lib.sh"
ensure_prereqs clickhouse curl python3
create_tables
tvmaze_run
