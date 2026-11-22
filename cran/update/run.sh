#!/usr/bin/env bash
# runner: inline
# mode: cron
# schedule: 20 3 * * 1
# timeout: 12h
# disk: 40G
# Weekly, not daily, and the reason is arithmetic rather than laziness. CRAN publishes a hundred
# or so new versions a day against twenty-six thousand packages, so a daily run would re-fetch
# 19.7 GB to change a third of a percent of the rows. Weekly keeps the table within a week of
# CRAN while asking Posit's CDN for the archive four times a month.
#
# A run that finds the index unchanged - same packages, same versions - exits having downloaded
# one file. See cran_fingerprint.
#
# The whole thing is replaced. Packages leave CRAN (archived for a failing check, withdrawn by
# their author) and appending would keep code that CRAN no longer offers.
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
source "$DATASET_DIR/lib.sh"
ensure_prereqs clickhouse curl python3
create_tables

cran_run

log "done: $(table_rows cran_packages) packages, $(table_rows cran_lines) lines"
