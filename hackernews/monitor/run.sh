#!/usr/bin/env bash
# runner: inline
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
assert_min_rows hackernews 40000000
assert_fresh hackernews update_time '15 MINUTE'
assert_fresh hackernews_changes update_time '15 MINUTE'
assert_fresh hackernews_top update_time '15 MINUTE'
assert_query "items are dense: >95% of ids up to max(id) present" "SELECT uniqExact(id) > 0.95 * max(id) FROM \`$DB\`.hackernews"
assert_query "hackernews_vectors has 28.7 M rows" "SELECT count() >= 28700000 FROM \`$DB\`.hackernews_vectors"
monitor_finish
