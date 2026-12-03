#!/usr/bin/env bash
# runner: inline
# mode: cron
# schedule: 20 3 * * *
# timeout: 20h
# disk: 20G
# Daily: ClickHouse publishes a few releases a week - patch releases of each supported branch, in
# amd64 and arm64 - and each is appended as soon as it is in the repository. Nothing already
# loaded is touched; a release is immutable.
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
source "$DATASET_DIR/lib.sh"
ensure_prereqs clickhouse curl python3
create_tables

clickhouse_binary_run

log "done: $(table_rows clickhouse_binary_versions) binaries, $(table_rows clickhouse_binary_bytes) bytes"
