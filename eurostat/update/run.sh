#!/usr/bin/env bash
# runner: inline
# mode: cron
# schedule: 30 12 * * *
# timeout: 24h
# Daily, and most days a few dozen datasets out of eight thousand.
#
# Eurostat publishes continuously - each dataset on its own calendar, with releases at 11:00
# Central European time - and the inventory gives the last data change of every one of them for
# the cost of a single four-megabyte request. So the daily question is only which datasets
# changed, and the answer is usually a handful.
#
# The tables are still rebuilt whole, because a release restates history: a revision to the
# national accounts changes figures back to the 1970s, and there is no sense in which a Eurostat
# dataset can be appended to.
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
source "$DATASET_DIR/lib.sh"
ensure_prereqs clickhouse curl gzip
eurostat_run
