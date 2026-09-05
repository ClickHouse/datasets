#!/usr/bin/env bash
# runner: inline
# mode: cron
# schedule: 0 11 * * 0
# timeout: 12h
# The country archive of the current year grows through the year: reload it weekly.
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
source "$DATASET_DIR/lib.sh"
ensure_prereqs clickhouse
create_tables
y="$(date -u +%Y)"
[ "$(date -u +%m)" != 01 ] || firms_load_year $(( y - 1 ))
firms_load_year "$y"
