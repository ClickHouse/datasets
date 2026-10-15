#!/usr/bin/env bash
# runner: inline
# mode: cron
# schedule: 40 7 * * *
# timeout: 6h
# The registries publish once a day. Nothing is deleted and nothing is re-read: the ledger names
# the days already loaded, so re-running the populate over the current month picks up exactly the
# files published since the last run and appends them. The cached directory listings are dropped
# first, because yesterday's listing does not have today's file in it.
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
source "$DATASET_DIR/lib.sh"
rm -f "$STATE_DIR"/index-*.tsv
exec "$DATASET_DIR/populate/run.sh"
