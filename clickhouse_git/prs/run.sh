#!/usr/bin/env bash
# runner: machine
# cpu: 8
# memory: 16G
# disk: 100G
# mode: cron
# schedule: * * * * *
# timeout: 48h
# Every minute: the pull requests that changed in clickhouse_github_issues - new, pushed to, merged,
# retargeted - diffed into clickhouse_pr_file_changes, clickhouse_pr_line_changes and
# clickhouse_pr_commits. The first run backfills all of them (hours); ticks exit on the lock meanwhile.
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
source "$DATASET_DIR/lib.sh"
ensure_prereqs clickhouse git python3
create_tables
pr_prepare
pr_update
