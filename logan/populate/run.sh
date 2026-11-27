#!/usr/bin/env bash
# runner: inline
# mode: once
# timeout: 3h
# One Parquet file read straight from s3://logan-pub; nothing touches the local disk.
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
source "$DATASET_DIR/lib.sh"
ensure_prereqs clickhouse curl
create_tables

logan_run
