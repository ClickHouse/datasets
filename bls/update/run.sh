#!/usr/bin/env bash
# runner: inline
# mode: cron
# schedule: 20 14 * * *
# timeout: 8h
# Daily, and most days it reloads a few files out of 1,700.
#
# BLS has no release calendar that a loader could follow - sixty-six surveys publish on their own
# schedules, the CPI between the 10th and 14th, payrolls on the first Friday, JOLTS six weeks in
# arrears, the injury surveys once a year - and a release restates history rather than appending
# to it, because seasonal adjustment revises the previous five years every January.
#
# So there is nothing incremental to fetch and the question each day is only which files changed.
# The directory listing answers it for the cost of one request per survey: a file whose size and
# timestamp match the local copy is not downloaded. The tables are then rebuilt from the cache,
# which is local and takes about as long as the parse. 14:20 UTC is after the usual 8:30 Eastern
# publication.
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
source "$DATASET_DIR/lib.sh"
ensure_prereqs clickhouse curl
bls_run
