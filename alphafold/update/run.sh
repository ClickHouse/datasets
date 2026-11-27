#!/usr/bin/env bash
# runner: inline
# mode: cron
# schedule: 0 4 * * 2
# timeout: 24h
# Weekly: a listing and one HEAD per provider file. The database is versioned (v6 in 2025-09) but
# community providers add and revise files between versions, so any changed file reloads the
# table - the whole table, since a provider file can also shrink.
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
source "$DATASET_DIR/lib.sh"
ensure_prereqs clickhouse curl
create_tables

af_run
