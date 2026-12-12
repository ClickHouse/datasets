#!/usr/bin/env bash
# runner: inline
# mode: cron
# schedule: 40 6 * * *
# timeout: 12h
# Picks up new snapshots. Inside Airbnb collects each of its ~120 areas about once a quarter (some
# monthly), so one or two new snapshots appear on an ordinary day; this reads the site's catalogue
# and loads whatever has no ledger row. When nothing is new it costs two small HTTP requests.
#
# Snapshots are only ever added. One that falls off the site's twelve-month archive stays here -
# that is most of the point of keeping it - and one that Inside Airbnb re-publishes under the same
# date is not re-read; drop its ledger rows and parts by query id to force that.
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
: "${IAB_JOBS:=2}"
source "$DATASET_DIR/lib.sh"

if [ "${1:-}" = "--unit" ]; then
    iab_load_unit "$2" "$3" "$4" "$5"
    exit $?
fi

ensure_prereqs clickhouse curl gzip python3
create_tables
iab_run
