#!/usr/bin/env bash
# runner: inline
# mode: cron
# schedule: 40 * * * *
# timeout: 2h
# Reloads a trailing window rather than only the new events: the catalog is revised in place for weeks
# after an event, so the same id comes back with a different magnitude, location or review status. The
# table is a ReplacingMergeTree on `updated`, which keeps the newest version of each (time, id).
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
source "$DATASET_DIR/lib.sh"
ensure_prereqs clickhouse curl
create_tables
from="$(sql_scalar "toDate(now() - INTERVAL ${USGS_WINDOW_DAYS:-30} DAY)")"
to="$(sql_scalar "toDate(now() + INTERVAL 1 DAY)")"
log "refreshing $from .. $to"
usgs_load_range usgs_earthquakes "$from" "$to"
log "done: $(table_rows usgs_earthquakes) events through $(ch_query "SELECT max(time) FROM \`$DB\`.usgs_earthquakes")"
