#!/usr/bin/env bash
# runner: inline
# mode: cron
# schedule: 20 5 14 * *
# timeout: 6h
# disk: 8G
# Monthly: asks Zenodo for the newest release and reloads everything if it is a new one. There were
# three releases in 2026.
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
source "$DATASET_DIR/lib.sh"
ensure_prereqs clickhouse curl wget unzip
create_tables
gmseus_run
