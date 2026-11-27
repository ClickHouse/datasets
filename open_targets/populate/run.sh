#!/usr/bin/env bash
# runner: inline
# mode: once
# timeout: 48h
# ~43 GB of Parquet from ftp.ebi.ac.uk, which is slow from here: most of a day. Resumable by dataset.
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
source "$DATASET_DIR/lib.sh"
ensure_prereqs clickhouse curl
create_tables

ot_run
