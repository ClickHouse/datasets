#!/usr/bin/env bash
# runner: inline
# mode: cron
# schedule: 20 5 * * *
# timeout: 6h
# Daily: the update index, the few hundred shows that changed since yesterday (303 in the 24 hours
# to 2026-11-28, two requests each), tombstones for shows TVmaze deleted, and a rebuild of the
# normalised tables. If the backfill has not finished, this carries it on where it stopped - it
# shares the populate's lock, so the two never run at once.
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
source "$DATASET_DIR/lib.sh"
ensure_prereqs clickhouse curl python3
create_tables
tvmaze_run
