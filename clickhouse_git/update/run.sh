#!/usr/bin/env bash
# runner: machine
# cpu: 8
# memory: 32G
# disk: 200G
# mode: cron
# schedule: 0 1 * * *
# timeout: 12h
# Daily: pull, rebuild the git-import tables (atomically, through staging tables), add today's file statistics
# and diff the pull requests whose head moved (clickhouse_pr_file_changes).
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
source "$DATASET_DIR/lib.sh"
ensure_prereqs clickhouse git scc python3
create_tables
git_prepare
git_import_all
d="$(ch_query "SELECT toDate(max(time)) + 1 FROM \`$DB\`.clickhouse_files")"
while [ "$d" \< "$(today_utc)" ] || [ "$d" = "$(today_utc)" ]; do scc_snapshot "$d"; d="$(date_add "$d" '1 DAY')"; done
git checkout -q master
pr_diffs_update
