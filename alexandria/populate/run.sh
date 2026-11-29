#!/usr/bin/env bash
# runner: inline
# mode: once
# timeout: 12h
# The whole of Alexandria: about 71 bzip2 JSON files, 4 GB compressed, some 6.5 million entries
# across PBE (3D, 2D, 1D), PBEsol and SCAN. One file at a time, ~20 s of parsing each, into a
# staging table that is swapped in whole. Resumable: a rerun continues from the staging ledger.
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
source "$DATASET_DIR/lib.sh"
ensure_prereqs clickhouse curl python3
create_tables

alex_run "${ALEX_FORCE:-0}"
