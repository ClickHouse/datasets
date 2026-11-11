#!/usr/bin/env bash
# runner: inline
# mode: cron
# schedule: 25 15 * * *
# timeout: 1h
# Daily, and a full reload every time. GML regenerates the Mauna Loa daily and weekly files and
# the global daily curve every morning (the files are stamped about 05:00, in a time zone they
# do not state - Boulder's, most likely, which makes it noon UTC), and the monthly and annual
# files once a month, restating the last year as it goes. Eighteen requests are cheaper than
# working out which ones changed.
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
source "$DATASET_DIR/lib.sh"
ensure_prereqs clickhouse curl
gml_run
