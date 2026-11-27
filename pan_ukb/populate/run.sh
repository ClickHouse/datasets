#!/usr/bin/env bash
# runner: inline
# mode: once
# timeout: 2000h
# 7,221 phenotype files, 6.7 TiB from S3, ~200 billion rows. Weeks. Resumable: a phenotype in
# pan_ukb_files is skipped.
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
source "$DATASET_DIR/lib.sh"
ensure_prereqs clickhouse curl pigz
create_tables

pu_run
