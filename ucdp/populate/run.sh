#!/usr/bin/env bash
# runner: inline
# mode: once
# timeout: 2h
# disk: 5G
# Every UCDP dataset this collection carries: the current GED, all 132 UCDP Candidate releases
# since 2018 and the seven yearly conflict-level files, about 650 MB of CSV, read into ten tables.
# The same code path as the weekly update, forced, so this exists to be the first run.
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
source "$DATASET_DIR/lib.sh"
ensure_prereqs clickhouse curl python3 unzip
create_tables

ucdp_run 1

log "done: $(table_rows ucdp_ged) GED events, $(table_rows ucdp_ged_candidate) candidate event rows"
