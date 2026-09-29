#!/usr/bin/env bash
# runner: inline
# mode: cron
# schedule: 40 3 * * 1
# timeout: 4h
# Weekly. New designations arrive daily and orbits are refitted as observations come in, but a
# refit moves an element in the sixth decimal place; nothing here is worth eight requests a day of
# someone else's service. The table is replaced, not appended, because a body's row is its current
# best orbit rather than an event.
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
source "$DATASET_DIR/lib.sh"
ensure_prereqs clickhouse curl python3
create_tables
sbdb_load jpl_sbdb_bodies
log "done: $(table_rows jpl_sbdb_bodies) small bodies"
