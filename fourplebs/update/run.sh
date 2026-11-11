#!/usr/bin/env bash
# runner: inline
# mode: cron
# schedule: 0 4 20 2,8 *
# timeout: 48h
# 4plebs publishes a new dump roughly once a year and the schedule cannot know when, so this
# looks twice a year and does nothing unless the identifier has changed. A new dump is the
# whole archive again rather than an increment, so finding one truncates and reloads.
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
source "$DATASET_DIR/lib.sh"
ensure_prereqs clickhouse curl gzip tar gcc python3
create_tables

plebs_run

log "done: $(table_rows fourplebs_posts) posts"
