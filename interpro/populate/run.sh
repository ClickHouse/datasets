#!/usr/bin/env bash
# runner: inline
# mode: once
# timeout: 48h
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
source "$DATASET_DIR/lib.sh"
ensure_prereqs clickhouse curl
create_tables

ip_small
ip_matches
