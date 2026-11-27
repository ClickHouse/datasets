#!/usr/bin/env bash
# runner: inline
# mode: once
# timeout: 240h
# The whole RefSeq release, ~5,500 flat files, ~900 GB of gzip, streamed. Days. Resumable.
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
source "$DATASET_DIR/lib.sh"
ensure_prereqs clickhouse curl pigz
create_tables

rs_run
