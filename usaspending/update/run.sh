#!/usr/bin/env bash
# runner: inline
# mode: cron
# schedule: 20 9 * * *
# timeout: 96h
# disk: 20G
# USAspending regenerates the whole award data archive about once a month (the 2026-11 generation
# is dated 20261106 and was published on the 9th). Each run lists the archive - five requests -
# and does nothing until a new generation is complete; then it rebuilds both tables from it,
# which takes the better part of a day. A run still building when cron fires again holds the
# lock, and the new one exits.
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
source "$DATASET_DIR/lib.sh"
ensure_prereqs clickhouse curl unzip python3
create_tables

usaspending_run "${USASPENDING_FORCE:-0}"

log "done: $(table_rows usaspending_contracts) contract and $(table_rows usaspending_assistance) assistance transactions"
