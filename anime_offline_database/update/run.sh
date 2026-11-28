#!/usr/bin/env bash
# runner: inline
# mode: cron
# schedule: 20 6 * * 0
# timeout: 1h
# Weekly, which is the cadence releases are named by; a week with no new release does nothing.
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
source "$DATASET_DIR/lib.sh"
ensure_prereqs clickhouse curl python3 zstd
create_tables
aod_run
