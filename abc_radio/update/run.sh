#!/usr/bin/env bash
# runner: inline
# mode: cron
# schedule: 35 4 * * *
# timeout: 6h
# Daily, at 04:35 UTC - mid-afternoon in Sydney, so "today" in the API is a UTC day that ended
# four and a half hours ago plus the morning of the next.
#
# The update is the populate: abc_radio_pending_days treats a day as settled only once it has been
# fetched a full day after it ended, so every run fetches today and the two days before it - about
# 75 requests - and anything older the ledger is missing, which after an outage is the backlog.
# It also reloads the station list.
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
source "$DATASET_DIR/lib.sh"
abc_radio_run
