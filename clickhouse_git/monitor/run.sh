#!/usr/bin/env bash
# runner: inline
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
assert_fresh clickhouse_commits time '3 DAY'
assert_fresh clickhouse_files time '2 DAY'
assert_min_rows clickhouse_commits 150000   # 172 k after the skip-paths and merge-commit filters
assert_min_rows clickhouse_line_changes 7000000
assert_query "file_changes and commits agree" "SELECT (SELECT uniqExact(commit_hash) FROM \`$DB\`.clickhouse_file_changes) BETWEEN 0.95 * (SELECT count() FROM \`$DB\`.clickhouse_commits) AND (SELECT count() FROM \`$DB\`.clickhouse_commits)"
monitor_finish
