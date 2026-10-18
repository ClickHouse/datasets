#!/usr/bin/env bash
# runner: inline
# mode: cron
# schedule: 35 5 * * *
# timeout: 12h
# Daily. Re-requests the current year for every country and endpoint, and takes the frequency days
# that have closed since the last run.
#
# The current year is refetched whole rather than appended to, because ENTSO-E revises: a value
# published this morning can be corrected next week, and a loader that only ever appends would
# keep the first version forever. The tables are not partitioned, so there is nothing to swap: the
# current year is topped up from a high-water mark (see ec_high_water in lib.sh), and a revision to
# a value already loaded is picked up by the next full `EC_REDO=1` run rather than silently.
#
# Past years are not touched. If the source revises 2019 this will not notice; re-run
# `EC_REDO=1 EC_FROM_YEAR=2019 populate/run.sh` when that matters.
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
source "$DATASET_DIR/lib.sh"

# Only this year, which is what populate/run.sh does anyway for the years the ledger already has.
export EC_FROM_YEAR="$(date -u +%Y)"
"$DATASET_DIR/populate/run.sh"

# Then the frequency, from the day after the last one loaded. A gap in the middle - a day that
# failed and was never recorded - is picked up here too, because the enumeration is driven by the
# ledger rather than by a high-water mark.
EC_ONLY=frequency EC_FREQ_FROM="${EC_FREQ_FROM:-2022-05-01}" "$DATASET_DIR/populate/run.sh"
