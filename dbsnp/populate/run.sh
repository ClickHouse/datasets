#!/usr/bin/env bash
# runner: inline
# mode: once
# timeout: 24h
# Both assemblies, ~54 GB of VCF streamed from NCBI; nothing stored locally.
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
source "$DATASET_DIR/lib.sh"
ensure_prereqs clickhouse curl pigz
create_tables

ds_load GRCh38
ds_load GRCh37
