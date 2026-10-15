#!/usr/bin/env bash
# runner: inline
# mode: cron
# schedule: 0 9 20 1,4,7,10 *
# timeout: 6h
# Ookla publishes a quarter at a time, a few weeks after it ends. Checking on the 20th of the
# month after each quarter closes catches it without polling a quarterly dataset daily; a quarter
# already in the ledger is skipped, so an early run costs one bucket listing.
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
exec "$DATASET_DIR/populate/run.sh"
