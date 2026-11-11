#!/usr/bin/env bash
# runner: inline
# mode: once
# timeout: 24h
# The dataset is static - it covers June 2016 to November 2019 and was published in January
# 2020 - so there is no update script. This runs once; re-running it is a no-op unless
# KEK_FORCE=1.
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
source "$DATASET_DIR/lib.sh"
ensure_prereqs clickhouse curl zstd tar
create_tables

kek_run

log "done: $(table_rows fourchan_pol_posts) posts in $(table_rows fourchan_pol_threads) threads,"
log "      $(table_rows fourchan_pol_entities) named entities"
