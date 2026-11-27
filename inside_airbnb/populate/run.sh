#!/usr/bin/env bash
# runner: inline
# mode: once
# timeout: 240h
# Every Inside Airbnb snapshot that can still be downloaded: the ~600 the live site lists and the
# several thousand older ones named by copies of the site in the Internet Archive, three files
# each. Resumable at any point - the ledger (inside_airbnb_files) records a file once it is in, and
# the next run takes the rest.
#
#   IAB_JOBS=3                  files in flight (default 3; the server is a single S3 bucket
#                               behind CloudFront, but it is someone's project, so stay modest)
#   IAB_FILES="calendar"        only these files (default: listings calendar reviews)
#   IAB_AREA='the-netherlands/%' only areas LIKE this, for a smoke test
#   IAB_FROM=2026-01-01         only snapshots from this date, for a smoke test
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
source "$DATASET_DIR/lib.sh"

if [ "${1:-}" = "--unit" ]; then
    iab_load_unit "$2" "$3" "$4" "$5"
    exit $?
fi

ensure_prereqs clickhouse curl gzip python3
create_tables
iab_run
log "done: $(table_rows inside_airbnb_listings) listing rows, $(table_rows inside_airbnb_calendar) calendar nights, $(table_rows inside_airbnb_reviews) review rows"
