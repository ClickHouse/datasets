#!/usr/bin/env bash
# runner: inline
# mode: cron
# schedule: 0 8 5 * *
# timeout: 3h
# BioGRID releases monthly. On the 5th: the zip is fetched (~180 MB) and loaded if its version is new.
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
source "$DATASET_DIR/lib.sh"
ensure_prereqs clickhouse curl unzip
create_tables

bg_run
