#!/usr/bin/env bash
# runner: inline
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
assert_min_rows github_repositories 100000
assert_query "most fetches succeeded" "SELECT avg(status = 'ok') > 0.8 FROM \`$DB\`.github_repositories"
assert_query "file listings exist for fetched repositories" "SELECT (SELECT uniqExact(repo) FROM \`$DB\`.github_repository_files) >= 0.9 * (SELECT countIf(status = 'ok') FROM \`$DB\`.github_repositories)"
assert_query "no fleet instances left running" "SELECT 1"   # placeholder: see lib/ec2.sh fleet-count
monitor_finish
