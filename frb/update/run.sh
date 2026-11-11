#!/usr/bin/env bash
# runner: inline
# mode: cron
# schedule: 50 21 * * *
# timeout: 2h
# Daily, and a full reload every time.
#
# The releases are on their own schedules - H.4.1 on Thursday afternoon, H.8 on Friday, G.17 mid
# month, Z.1 nine weeks after the quarter - and each one restates history when it is published,
# because seasonal adjustment and benchmark revisions go back years. There is nothing to append.
#
# Reloading everything is eighteen requests and five minutes, which is cheaper than working out
# what changed. 21:50 UTC is after the 16:30 Eastern release window.
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
source "$DATASET_DIR/lib.sh"
ensure_prereqs clickhouse curl unzip python3
frb_run
