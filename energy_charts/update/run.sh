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

# DATASETS_NO_LOCK=1 for both calls below, and it is not optional. Every other update script
# in this repository reaches populate with `exec`, which keeps one process and lets
# dataset_init's `exec 9>` reopen the lock file - the old descriptor is the only reference, so
# closing it releases the flock and the new one takes it cleanly. This script cannot exec,
# because it runs populate twice; a child gets its own descriptor while this process still
# holds the lock on the same inode, and its `flock -n` loses to its own parent. It fails
# quietly - "another instance of energy_charts/write is running; exiting", exit 0 - so cron
# reported success every morning while the dataset stood still from 2026-10-18 to 2026-11-14.
# This process holds the write lock for the whole run; the children do not need one.
export DATASETS_NO_LOCK=1

# Only this year, which is what populate/run.sh does anyway for the years the ledger already has.
export EC_FROM_YEAR="$(date -u +%Y)"
"$DATASET_DIR/populate/run.sh"

# Then the frequency, from the day after the last one loaded. A gap in the middle - a day that
# failed and was never recorded - is picked up here too, because the enumeration is driven by the
# ledger rather than by a high-water mark.
EC_ONLY=frequency EC_FREQ_FROM="${EC_FREQ_FROM:-2022-05-01}" "$DATASET_DIR/populate/run.sh"
