#!/usr/bin/env bash
# runner: inline
# mode: once
# timeout: 12h
# The first load of both tables. Nothing is written to the local disk; both stream from the source.
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
source "$DATASET_DIR/lib.sh"
ensure_prereqs clickhouse curl
create_tables

sra_load_runs
sra_load_accessions
