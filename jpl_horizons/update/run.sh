#!/usr/bin/env bash
# runner: inline
# mode: cron
# schedule: 30 5 * * *
# timeout: 12h
# Daily, and only the tail. A spacecraft's past trajectory is a reconstruction that JPL revises
# rarely, so re-fetching sixty years of Voyager every night would be exactly the "redundant request"
# the fair use policy asks us not to make. HORIZONS_SINCE makes each craft's request start from the
# last day already held.
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
source "$DATASET_DIR/lib.sh"
ensure_prereqs clickhouse curl python3
create_tables
HORIZONS_INCREMENTAL=1 horizons_load jpl_horizons_spacecraft jpl_horizons_vectors
log "done: $(table_rows jpl_horizons_vectors) daily positions held"
