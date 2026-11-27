#!/usr/bin/env bash
# runner: inline
# mode: cron
# schedule: 0 5 1 * *
# timeout: 24h
# dbSNP publishes a build every year or so (157 in 2024-12). Monthly: two HEADs and two header
# reads; a reload only when the build or the file size has changed.
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
source "$DATASET_DIR/lib.sh"
ensure_prereqs clickhouse curl pigz
create_tables

ds_load GRCh38
ds_load GRCh37
