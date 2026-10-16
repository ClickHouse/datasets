#!/usr/bin/env bash
# runner: inline
# mode: cron
# schedule: 50 12 * * *
# timeout: 4h
# One new trace a day on the active samplepoint. The ledger means a normal run re-reads only the
# current month, and the archive is small enough that this costs a few dozen small requests.
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
rm -rf "$STATE_DIR/listing"
exec "$DATASET_DIR/populate/run.sh"
