#!/usr/bin/env bash
# runner: inline
# mode: cron
# schedule: 30 8 * * *
# timeout: 6h
# disk: 20G
# Daily, after the SEC's nightly rebuilds: submissions.zip is regenerated around 04:20 UTC and the
# full index around 06:00.
#
# - The filing index: 136 HEAD requests, the current quarter's master.gz (it changes every night)
#   and any older one whose ETag moved, then a rebuild of the table from the local copies.
# - The company register and filing details: rebuilt when submissions.zip has a new ETag, which
#   is every day - a 1.6 GB download and about ten minutes of parsing.
# - The insider, 13F and Form D data sets: whatever zips the listing pages show that the ledger
#   does not have. New ones appear a few times a quarter; most days this is three page reads.
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
source "$DATASET_DIR/lib.sh"
ensure_prereqs clickhouse curl unzip
create_tables
sec_start_run

sec_index_run "${SEC_FORCE:-0}"
sec_companies_run "${SEC_FORCE:-0}"
for family in $SEC_FAMILIES; do
    sec_load_family "$family"
done
log "done: $(table_rows sec_edgar_filings) filings, $(table_rows sec_edgar_companies) filers"
