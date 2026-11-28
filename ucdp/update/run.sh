#!/usr/bin/env bash
# runner: inline
# mode: cron
# schedule: 0 6 * * 1
# timeout: 2h
# disk: 5G
# UCDP publishes a candidate release a month, on no fixed day (October 2026's appeared on
# November 21), a cumulative re-issue every quarter or so, and the yearly datasets each June.
# Asking weekly costs two page loads and a dozen HEAD requests when nothing has changed; when the
# list of files changes, the new ones are fetched and every table is rebuilt from the local
# copies.
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
source "$DATASET_DIR/lib.sh"
ensure_prereqs clickhouse curl python3 unzip
create_tables

ucdp_run "${UCDP_FORCE:-0}"

log "done: $(table_rows ucdp_ged) GED events, $(table_rows ucdp_ged_candidate) candidate event rows"
