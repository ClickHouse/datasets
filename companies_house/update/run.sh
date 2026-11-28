#!/usr/bin/env bash
# runner: inline
# mode: cron
# schedule: 15 11 * * *
# timeout: 6h
# disk: 25G
# The PSC snapshot is replaced every morning before 10:00 UK time and the company snapshot
# within five working days of each month end. Each run asks both pages which file is current and
# rebuilds whichever has a new date - PSC nearly every day, companies once a month. The PSC part
# runs first, so a company page that is down (the site answers "Service Unavailable" with HTTP
# 200 when it is) stops the run only after the PSC tables are current.
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
source "$DATASET_DIR/lib.sh"
ensure_prereqs clickhouse curl unzip
create_tables

ch_psc_run "${CH_FORCE:-0}"
ch_company_run "${CH_FORCE:-0}"

log "done: $(table_rows companies_house_companies) companies, $(table_rows companies_house_psc) PSC records"
