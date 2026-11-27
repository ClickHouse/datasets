#!/usr/bin/env bash
# runner: inline
# mode: once
# timeout: 240h
# The whole GenBank release: ~9,600 files, 3.7 TiB of gzip, streamed. Days. Resumable: a file with
# a ledger row for the current release is skipped, so stop and restart freely.
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
source "$DATASET_DIR/lib.sh"
ensure_prereqs clickhouse curl pigz
create_tables

gb_run
