#!/usr/bin/env bash
# runner: inline
# mode: once
# timeout: 12h
# Three serial requests per spacecraft - two to find the trajectory window, one for the vectors -
# for 276 spacecraft. JPL's fair use policy allows one request at a time, so this takes an hour or
# so and is meant to.
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
source "$DATASET_DIR/lib.sh"
ensure_prereqs clickhouse curl python3
create_tables
horizons_load jpl_horizons_spacecraft jpl_horizons_vectors
log "done: $(table_rows jpl_horizons_spacecraft) spacecraft, $(table_rows jpl_horizons_vectors) daily positions"
