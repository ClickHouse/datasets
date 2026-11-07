#!/usr/bin/env bash
# runner: inline
# mode: cron
# schedule: 0 5 15 * *
# timeout: 48h
# NARA republishes the catalogue periodically. New prefixes are picked up; an existing one is
# not re-read, because with no partitions there is no cheap way to replace it and a full
# reload means dropping the table.
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
source "$DATASET_DIR/lib.sh"
if [ "${1:-}" = "--prefix" ]; then nara_one "$2"; exit $?; fi
ensure_prereqs clickhouse aws
create_tables
nara_backfill
