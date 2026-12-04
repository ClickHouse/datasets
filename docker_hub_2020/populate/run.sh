#!/usr/bin/env bash
# runner: inline
# mode: once
# timeout: 12h
# The whole ICSME 2020 Docker Hub data set: a 39 GB pg_dump from Zenodo, split into its ten COPY
# blocks and loaded table by table. Idempotent: a table whose row count matches is skipped.
#   DH2020_ONLY=<source table>  load one table (smoke tests); DH2020_KEEP=1 keeps the split files
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
source "$DATASET_DIR/lib.sh"
ensure_prereqs clickhouse curl aria2
create_tables
dh2020_run
