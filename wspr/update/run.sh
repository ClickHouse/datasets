#!/usr/bin/env bash
# runner: inline
# mode: cron
# schedule: 20 6 * * *
# timeout: 12h
# Daily, and on most days it will do nothing at all.
#
# WSPRnet's monthly archive stopped on 1 May 2026: the newest file holds three hours of data and
# every month after it is 404. Spots are still being reported - db1.wspr.live is half a billion
# rows ahead - so what broke is the job that cuts the files, not the network. This runs daily to
# find out the morning it is fixed, because when it is, there will be five months of backlog to
# fetch and nobody will announce it.
#
# The cached listing is dropped first: yesterday's listing cannot contain a file published today.
# Everything else is the populate script, which loads whatever months the ledger does not have.
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
source "$DATASET_DIR/lib.sh"
rm -f "$STATE_DIR/index.tsv"
exec "$DATASET_DIR/populate/run.sh"
