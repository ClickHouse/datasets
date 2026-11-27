#!/usr/bin/env bash
# runner: inline
# mode: cron
# schedule: 0 2 * * 0
# timeout: 48h
# UniProt releases every eight weeks. Weekly, one request for relnotes.txt; each table is reloaded
# when the release named there is not the one it holds.
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
source "$DATASET_DIR/lib.sh"
ensure_prereqs clickhouse curl pigz
create_tables

up_relnotes
up_load_proteins
up_load_idmapping
up_load_uniref
