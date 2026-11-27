#!/usr/bin/env bash
# runner: inline
# mode: once
# timeout: 3h
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
source "$DATASET_DIR/lib.sh"
ensure_prereqs clickhouse curl pigz
create_tables

go_load_terms
go_load_annotations
