#!/usr/bin/env bash
# runner: inline
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
assert_fresh github_repos time '2 DAY'
assert_fresh github_users time '2 DAY'
assert_query "at least 5000 repositories in the latest snapshot" "SELECT count() >= 5000 FROM \`$DB\`.github_repos WHERE time >= now() - INTERVAL 2 DAY"
monitor_finish
