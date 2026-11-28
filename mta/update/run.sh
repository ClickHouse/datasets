#!/usr/bin/env bash
# runner: inline
# mode: cron
# schedule: 15 8 * * *
# timeout: 23h
# The live datasets move daily (hourly ridership, congestion zone entries, daily ridership) or
# monthly (origin-destination, segment speeds, bus stop ridership). A run fetches every dataset's
# metadata, counts by month only those whose rowsUpdatedAt has moved, and reloads the months whose
# count changed - usually the current month of a handful of tables.
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
exec "$DATASET_DIR/populate/run.sh"
