#!/usr/bin/env bash
# runner: inline
# mode: cron
# schedule: 40 4 * * *
# timeout: 12h
# The same cycle as populate. Each day it fetches yesterday from the API, and fetches again every
# day of the last 30 that is still short of OONI's own count - probes upload late, by days and
# sometimes weeks. It also reloads the test lists, and any export file whose size has changed.
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
source "$DATASET_DIR/lib.sh"

case "${1:-}" in
    --export)  ooni_load_export "$2"; exit $? ;;
    --api-day) ooni_load_api_day "$2" "$3"; exit $? ;;
esac

ensure_prereqs clickhouse curl
create_tables
ooni_sync "$SCRIPT_PATH"
