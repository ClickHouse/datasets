#!/usr/bin/env bash
# runner: inline
# mode: cron
# schedule: 30 7 * * *
# timeout: 23h
# disk: 5G
# Daily: re-reads the current and the previous month of postings for both endpoints (the
# quarterly deadlines - the 20th of January, April, July and October - bring 20,000 filings in a
# few days), loads any month not loaded yet, and once a week asks the API for every month's count
# and re-reads the months whose count has moved since they were loaded - an amendment is a new
# filing in the month it is posted, so old months should not move, and the recount is there to
# notice when the Senate withdraws or back-dates one. Two months is about 2,000
# requests at a quiet time and 4,000 after a deadline: two to five hours anonymously, minutes with
# LDA_API_KEY. The weekly recount adds 674 requests.
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
source "$DATASET_DIR/lib.sh"
ensure_prereqs clickhouse curl python3
create_tables

lda_run update

log "done: $(ch_query "SELECT uniqExact(filing_uuid) FROM \`$DB\`.senate_lda_filings") filings"
