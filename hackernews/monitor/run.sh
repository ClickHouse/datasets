#!/usr/bin/env bash
# runner: inline
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
assert_min_rows hackernews 40000000
assert_fresh hackernews update_time '15 MINUTE'
assert_fresh hackernews_changes update_time '15 MINUTE'
assert_fresh hackernews_top update_time '15 MINUTE'
# 90%, because that is what the API gives. Hacker News issues an id to everything and then
# returns null for the ones that were deleted outright, so the ids are dense with holes in:
# 46,441,293 items against a maximum id of 50,508,854 on 2026-11-15, which is 91.95%. A floor
# of 95% was never met and could not be.
assert_query "items are dense: >90% of ids up to max(id) present" "
    SELECT uniqExact(id) > 0.90 * max(id) FROM \`$DB\`.hackernews"

# What the dictionary was for, asserted directly on the data instead.
#
# The `hackernews_parents` dictionary cannot load on this writer: its CLICKHOUSE source
# authenticates as `default`, this server has a password on `default`, and a password belongs
# in neither a published definition nor system.query_log. It is still right for a reader, whose
# `default` has none - but checking that it is LOADED is checking our own configuration rather
# than the collection, and it failed here for ever. The loaders resolve root_id themselves, so
# what matters is that the answer is correct: every item has a root, and a story is its own.
assert_query "every item has a root" "
    SELECT countIf(root_id = 0) = 0 FROM \`$DB\`.hackernews"
assert_query "a story is its own root" "
    SELECT countIf(type = 'story' AND root_id != id) = 0 FROM \`$DB\`.hackernews"
assert_query "root_id points at stories (sample of recent comments)" "SELECT avg(r.type != 'comment') > 0.99 FROM (SELECT root_id FROM \`$DB\`.hackernews WHERE type = 'comment' AND time >= now() - INTERVAL 1 DAY) AS c INNER JOIN (SELECT id, type FROM \`$DB\`.hackernews) AS r ON c.root_id = r.id"
monitor_finish
