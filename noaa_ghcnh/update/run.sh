#!/usr/bin/env bash
# runner: inline
# mode: cron
# schedule: 0 4 * * *
# timeout: 12h
# GHCNh is updated daily: reload the current year (and the previous one in January).
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
source "$DATASET_DIR/lib.sh"
ensure_prereqs clickhouse
create_tables
cd "$WORK_DIR"
y="$(date -u +%Y)"
[ "$(date -u +%m)" != 01 ] || ghcnh_load_year $(( y - 1 ))
ghcnh_load_year "$y"
