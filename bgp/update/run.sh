#!/usr/bin/env bash
# runner: inline
# mode: cron
# schedule: 15 2 * * *
# timeout: 20h
# Yesterday and the day before, for every collector in scope. Daily rather than hourly: a day is
# the unit of work, so an hourly run would re-read the same day's files all day, and the ledger
# would have to be unpicked to let it. A day that is already in the ledger is skipped.
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
source "$DATASET_DIR/lib.sh"
ensure_prereqs clickhouse curl
command -v bgpdump >/dev/null 2>&1 || apt_install bgpdump
create_tables

# Today's day is never complete, so it is not loaded at all until tomorrow. Yesterday may still
# have been incomplete when it was first read - a collector publishing late - so its ledger row is
# dropped and the day re-read. Dropping the rows first would need a mutation on a table of
# hundreds of billions of rows; instead the day is only ever read once it is closed.
export BGP_FROM BGP_TO
BGP_FROM="$(date_add "$(today_utc)" '-2 DAY')"
BGP_TO="$(date_add "$(today_utc)" '-1 DAY')"
exec "$DATASET_DIR/populate/run.sh"
