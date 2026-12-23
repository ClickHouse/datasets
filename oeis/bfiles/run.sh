#!/usr/bin/env bash
# runner: inline
# mode: cron
# schedule: 50 6 * * *
# timeout: 16h
# Keeps oeis_bfiles in step with OEIS: fetches the b-files that are new or have changed since the
# last run, and removes the ones that were withdrawn. Daily, just after the entries are reloaded,
# because the monitor compares the two. About sixty files a day, so about ten minutes.
#
# On an empty table the same code is the initial crawl: everything is new. That is 221,000
# requests at the ten seconds apart oeis.org asks for, about twenty-five days, done in runs of
# OEIS_BFILE_SECONDS each.
#
#   OEIS_BFILE_SECONDS=18000 time budget for this run's requests (default five hours)
#   OEIS_BFILE_PAUSE=15      seconds between requests; may only be raised above robots.txt
#   OEIS_BFILE_LIMIT=20      stop after this many files; for a smoke test
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
source "$DATASET_DIR/lib.sh"
ensure_prereqs clickhouse curl wget python3
create_tables
oeis_bfiles_refresh
