#!/usr/bin/env bash
# runner: machine
# cpu: 8
# memory: 32G
# disk: 200G
# mode: cron
# schedule: 0 1 * * *
# timeout: 6h
# Daily: pull, rebuild the git-import tables (atomically, through staging tables) and add today's file statistics.
# The pull request tables are kept up to date by clickhouse_git/prs, every minute.
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
source "$DATASET_DIR/lib.sh"
ensure_prereqs clickhouse git scc
create_tables
git_prepare
git_import_all
d="$(ch_query "SELECT toDate(max(time)) + 1 FROM \`$DB\`.clickhouse_files")"
while [ "$d" \< "$(today_utc)" ] || [ "$d" = "$(today_utc)" ]; do scc_snapshot "$d"; d="$(date_add "$d" '1 DAY')"; done
git checkout -q master
