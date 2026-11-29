#!/usr/bin/env bash
# runner: inline
# mode: once
# timeout: 12h
# All of PetDB 2.0: every analysis and every value, read from the EarthChem API in 256 shards and
# swapped in whole. About 260 requests, forty minutes at two at a time (2026-11-29). Interrupted,
# it resumes from the shards already staged; see lib.sh.
#
#   EARTHCHEM_JOBS=2          shards in flight
#   EARTHCHEM_SHARDS="ab ff"  only these shards - smoke tests; such a run stages and never swaps
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
source "$DATASET_DIR/lib.sh"

if [ "${1:-}" = "--unit" ]; then
    earthchem_load_shard "$2"
    exit $?
fi

ensure_prereqs clickhouse curl python3
create_tables
earthchem_reload
