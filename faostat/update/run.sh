#!/usr/bin/env bash
# runner: inline
# mode: cron
# schedule: 40 3 * * 2
# timeout: 8h
# Weekly, and a full reload.
#
# FAO revises its domains on their own calendars - production once a year in December, trade
# through the year, emissions annually - and a release restates history rather than appending to
# it, because a country's submission can change figures back to 1961. 1.5 GB once a week is
# cheaper than working out what moved.
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
source "$DATASET_DIR/lib.sh"
ensure_prereqs clickhouse curl unzip python3
faostat_run
