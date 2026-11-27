#!/usr/bin/env bash
# runner: inline
# mode: cron
# schedule: 0 6 1 * *
# timeout: 3h
# Logan is released in frozen versions, months apart. Monthly, one listing request; a load only
# when a newer logan-seqstats-contigs-v*.parquet has appeared.
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
source "$DATASET_DIR/lib.sh"
ensure_prereqs clickhouse curl
create_tables

logan_run
