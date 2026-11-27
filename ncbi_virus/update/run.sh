#!/usr/bin/env bash
# runner: inline
# mode: cron
# schedule: 0 3 * * 6
# timeout: 12h
# disk: 300G
# NCBI rebuilds both files about daily. The table is reloaded weekly rather than daily: a reload
# reads 279 GiB of FASTA and rewrites ~17 GiB, and a week's new sequences are a fraction of a
# percent of the archive. Two HEADs and nothing else when NCBI has published nothing new.
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
source "$DATASET_DIR/lib.sh"
ensure_prereqs clickhouse curl zstd
create_tables

nv_run
