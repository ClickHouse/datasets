#!/usr/bin/env bash
# runner: inline
# mode: once
# timeout: 720h
# All three datasets, ~1.5 TiB of VCF streamed from S3, GN_JOBS chromosomes at a time. Resumable:
# a file with a row in gnomad_files is skipped, so stop and restart freely.
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
source "$DATASET_DIR/lib.sh"
ensure_prereqs clickhouse curl pigz
create_tables

gn_run exomes genomes joint
