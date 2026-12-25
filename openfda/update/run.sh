#!/usr/bin/env bash
# runner: inline
# mode: cron
# schedule: 40 7 * * 6
# Weekly, after FDA rewrites its files at about 06:00 UTC. Only the endpoints with a new export are loaded.
# timeout: 5d
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
source "$DATASET_DIR/lib.sh"
ensure_prereqs clickhouse python3 unzip
create_tables
openfda_run
