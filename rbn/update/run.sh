#!/usr/bin/env bash
# runner: inline
# mode: cron
# schedule: 50 6 * * *
# timeout: 12h
# RBN publishes yesterday's file some time after midnight UTC. Nothing is deleted and nothing is
# re-read: the ledger names the days already loaded, so re-running the populate over the current
# month picks up exactly the files published since the last run and appends them.
#
# There is no cached listing to drop - the archive has no listing, the loader generates dates - so
# this is the populate script and nothing else.
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
exec "$DATASET_DIR/populate/run.sh"
