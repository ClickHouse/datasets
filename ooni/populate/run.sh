#!/usr/bin/env bash
# runner: inline
# mode: once
# timeout: 120h
# Every OONI measurement since 2012 - OONI's fastpath export (2012-12 to 2025-05-20, 2.8 billion
# rows) and every later or short day from api.ooni.io (~1 billion) - plus OONI's raw-measurement
# index and the Citizen Lab test lists. Safe to interrupt and re-run: ooni_loads records what
# landed, and a re-run loads only what it does not hold.
#
#   OONI_EXPORT_JOBS=3   export files loading at once
#   OONI_API_JOBS=2      days fetched from the API at once - see lib.sh before raising it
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
