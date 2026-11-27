#!/usr/bin/env bash
# runner: inline
# mode: once
# timeout: 48h
# 23 chromosome VCFs, ~33 GB, from the EBI FTP (slow from here). Resumable by chromosome.
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
source "$DATASET_DIR/lib.sh"
ensure_prereqs clickhouse curl pigz
create_tables

kg_run
