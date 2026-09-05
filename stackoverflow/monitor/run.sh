#!/usr/bin/env bash
# runner: inline
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
assert_min_rows stackoverflow_posts 59000000
assert_min_rows stackoverflow_votes 238000000
assert_min_rows stackoverflow_comments 90000000
assert_min_rows stackoverflow_users 22000000
assert_min_rows stackoverflow_badges 51000000
assert_min_rows stackoverflow_postlinks 6500000
assert_min_rows stackoverflow_posthistory 160000000
assert_query "posts are less than 200 days old" "SELECT max(CreationDate) > now() - INTERVAL 200 DAY FROM \`$DB\`.stackoverflow_posts"
monitor_finish
