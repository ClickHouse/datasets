#!/usr/bin/env bash
# runner: inline
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
assert_min_rows hackernews 40000000
assert_fresh hackernews update_time '15 MINUTE'
assert_fresh hackernews_changes update_time '15 MINUTE'
assert_fresh hackernews_top update_time '15 MINUTE'
assert_query "items are dense: >95% of ids up to max(id) present" "SELECT uniqExact(id) > 0.95 * max(id) FROM \`$DB\`.hackernews"
assert_query "the parents dictionary is loaded" "SELECT status = 'LOADED' AND element_count > 40000000 FROM system.dictionaries WHERE database = '$DB' AND name = 'hackernews_parents'"
assert_query "root_id points at stories (sample of recent comments)" "SELECT avg(r.type != 'comment') > 0.99 FROM (SELECT root_id FROM \`$DB\`.hackernews WHERE type = 'comment' AND time >= now() - INTERVAL 1 DAY) AS c INNER JOIN (SELECT id, type FROM \`$DB\`.hackernews) AS r ON c.root_id = r.id"
monitor_finish
