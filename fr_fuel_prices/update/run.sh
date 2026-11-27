#!/usr/bin/env bash
# runner: inline
# mode: cron
# schedule: 40 1 * * *
# timeout: 4h
# The current year's archive is regenerated every night around 23:40 Paris time (21:40-22:40
# UTC), so this runs a few hours later and rebuilds. Only the files whose size or Last-Modified
# changed are downloaded again - normally just the current year's 34 MB; the closed years come
# from the cache in $STATE_DIR/files.
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
source "$DATASET_DIR/lib.sh"
ensure_prereqs clickhouse python3 curl wget unzip
create_tables
ffp_build
log "done: latest report $(ch_query "SELECT max(time) FROM \`$DB\`.fr_fuel_prices"), $(table_rows fr_fuel_prices) in all"
