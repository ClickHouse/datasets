#!/usr/bin/env bash
# runner: inline
# mode: cron
# schedule: 30 5 12 * *
# timeout: 24h
# AFLOW grows in irregular batches and publishes no release dates or change feed. Monthly, one
# request asks AFLUX how many entries it has; the whole database is rebuilt (the populate's
# five-hour fetch) only when that number has changed, when a build is still in progress, or
# once a year regardless - recomputed entries do not change the count.
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
source "$DATASET_DIR/lib.sh"
ensure_prereqs clickhouse curl
create_tables

age_days="$(ch_query "SELECT ifNull(dateDiff('day', max(loaded_at), now()), 100000) FROM \`$DB\`.aflow_slices WHERE swapped = 1")"
if [ -n "$(state_get build)" ] || [ "$age_days" -ge 365 ] || aflow_changed; then
    aflow_run
else
    log "AFLOW unchanged since the last build ($age_days days ago); nothing to do"
fi
