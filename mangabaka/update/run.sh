#!/usr/bin/env bash
# runner: inline
# mode: cron
# schedule: 10 5 * * *
# timeout: 2h
# MangaBaka regenerates its dump nightly; the catalogue is edited all day, so daily.
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
source "$DATASET_DIR/lib.sh"
ensure_prereqs clickhouse curl python3 zstd
create_tables
mangabaka_run
