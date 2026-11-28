#!/usr/bin/env bash
# runner: inline
# mode: once
# timeout: 168h
# disk: 5G
# Every LDA filing and LD-203 contribution report since 1999, crawled from the lda.gov API a month
# of postings at a time: about 2.0 million filings and 0.68 million contribution reports, 107,000
# pages of 25. Anonymously the API allows 15 requests a minute, so this takes about five days;
# with LDA_API_KEY in config.env (free, https://lda.gov/api/register/) it allows 120 and takes
# about fifteen hours.
#
# Resumable at the page: a month's pages are kept in $WORK_DIR until the month is loaded, and
# senate_lda_units records every month that is. A rerun carries on with the first month missing.
#
#   LDA_ENDPOINTS=filings        one endpoint only
#   LDA_ONLY_UNIT=2024-03        one month only (smoke test)
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
source "$DATASET_DIR/lib.sh"
ensure_prereqs clickhouse curl python3
create_tables

lda_run populate

log "done: $(ch_query "SELECT uniqExact(filing_uuid) FROM \`$DB\`.senate_lda_filings") filings"
