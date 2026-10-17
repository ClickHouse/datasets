#!/usr/bin/env bash
# runner: inline
# mode: once
# timeout: 6h
# The whole encyclopedia: one 207 MB tarball, 400,379 sequences, 17.8 million terms.
#
# The source is the OEIS Foundation's own git export, which is a complete snapshot regenerated
# daily - so there is nothing incremental to do and nothing to reconcile against a previous run.
# All three tables are replaced whole, which takes a few minutes.
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
source "$DATASET_DIR/lib.sh"
ensure_prereqs clickhouse curl wget python3
create_tables
oeis_load
log "done: $(table_rows oeis) terms across $(table_rows oeis_sequences) sequences"
