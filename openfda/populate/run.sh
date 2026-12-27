#!/usr/bin/env bash
# runner: inline
# mode: once
# timeout: 4d
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
source "$DATASET_DIR/lib.sh"
ensure_prereqs clickhouse python3 unzip
create_tables
openfda_run
