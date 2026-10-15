#!/usr/bin/env bash
# runner: inline
# mode: cron
# schedule: 35 10 * * *
# timeout: 6h
# CAIDA archives one dump a day. The ledger skips the days already loaded, so a normal run is one
# listing and one dump.
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
rm -f "$STATE_DIR"/listing-*.html
exec "$DATASET_DIR/populate/run.sh"
