#!/usr/bin/env bash
# runner: inline
# mode: once
# timeout: 4h
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
source "$DATASET_DIR/lib.sh"
ensure_prereqs clickhouse curl unzip pigz
create_tables

hpa_run
