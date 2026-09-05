#!/usr/bin/env bash
# runner: inline
# mode: cron
# schedule: 0 8 * * *
# timeout: 12h
# TLC publishes a month about two months after its end; loads any newly published months and mirrors the files.
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
source "$DATASET_DIR/lib.sh"
ensure_prereqs clickhouse aws wget curl
create_tables
cd "$WORK_DIR"
for kind in yellow green fhvhv; do tlc_catch_up "$kind"; done
