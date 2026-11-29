#!/usr/bin/env bash
# runner: inline
# mode: cron
# schedule: 40 7 * * 3
# timeout: 3h
# The Materials Project releases a database version every few months, staged on S3 weeks before
# it goes live, and rewrites single collections in between. Weekly, each collection's Delta log is
# read (a handful of small GETs) and a collection is reloaded only when its live files changed.
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
source "$DATASET_DIR/lib.sh"
ensure_prereqs clickhouse curl python3
create_tables

mp_run
