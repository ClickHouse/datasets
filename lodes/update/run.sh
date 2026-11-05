#!/usr/bin/env bash
# runner: inline
# mode: cron
# schedule: 10 8 * * 2
# timeout: 72h
# Weekly. LEHD publishes once a year - a new year of every state, and a restatement of the older
# ones - so this is a check rather than a refresh: the server is listed, anything not in the
# ledger is fetched, and in most weeks that is nothing.
#
# A restatement is not picked up. LEHD revises previous years when it reprocesses, and the ledger
# records a file as done by (dataset, state, part, year) without looking at its vintage stamp. The
# stamp IS recorded, so a reload is a decision rather than a guess:
#
#   LODES_REDO=1 populate/run.sh
#
# Done whole, that is 45 GB and several days, which is why it is not on a cron.
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
source "$DATASET_DIR/lib.sh"
exec "$DATASET_DIR/populate/run.sh"
