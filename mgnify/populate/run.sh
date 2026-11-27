#!/usr/bin/env bash
# runner: inline
# mode: once
# timeout: 400h
# ~1.8 TB of Parquet from ftp.ebi.ac.uk at ~1 MB/s per connection: days. Resumable by table.
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
source "$DATASET_DIR/lib.sh"
ensure_prereqs clickhouse curl
create_tables

mg_run
