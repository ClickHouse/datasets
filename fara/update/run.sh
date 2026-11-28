#!/usr/bin/env bash
# runner: inline
# mode: cron
# schedule: 30 13 * * *
# timeout: 1h
# disk: 1G
# The FARA Unit regenerates all four bulk files every day; their Last-Modified has been about
# 10:15 UTC. Each run downloads the four (5 MB of zips), and rebuilds every table when any of
# them has changed since the last build - which is every day.
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
source "$DATASET_DIR/lib.sh"
ensure_prereqs clickhouse curl unzip python3
create_tables

fara_run "${FARA_FORCE:-0}"

log "done: $(table_rows fara_registrants) registrants, $(table_rows fara_foreign_principals) foreign principals"
