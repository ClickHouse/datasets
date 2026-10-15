#!/usr/bin/env bash
# runner: inline
# mode: cron
# schedule: 50 8 * * *
# timeout: 6h
# One new dump per trust anchor per day. Nothing is deleted and nothing is re-read: the ledger
# names the days already loaded, and the current month's day listing is the only one re-fetched.
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
exec "$DATASET_DIR/populate/run.sh"
