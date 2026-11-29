#!/usr/bin/env bash
# runner: inline
# mode: cron
# schedule: 40 5 3 * *
# timeout: 12h
# Monthly, on the 3rd: the whole of PetDB again, swapped in only if it passes the same checks as
# the populate. PetDB has no release cycle and no change feed - papers are added as the curators
# get to them, and existing records are corrected in place - so the only faithful update is a full
# reload, and at forty minutes and 260 requests a month that is cheap for both sides.
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
source "$DATASET_DIR/lib.sh"
ensure_prereqs clickhouse curl python3
create_tables
earthchem_reload
