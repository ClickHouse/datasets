#!/usr/bin/env bash
# runner: inline
# mode: cron
# schedule: 20 11 * * *
# timeout: 12h
# Daily. EIA refreshes the bulk file every evening US Eastern - the copy fetched on 2026-10-17 was
# stamped the previous evening - and the file holds everything older than seven days, so a day's
# delay costs nothing and a week's would start losing the tail.
#
# Each run replaces both tables with the new file. There is no incremental path and there does not
# need to be: the whole snapshot is 665 MB and arrives in fifteen seconds, which is cheaper than
# the code to work out what changed.
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
exec "$DATASET_DIR/populate/run.sh"
