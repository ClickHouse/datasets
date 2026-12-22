#!/usr/bin/env bash
# runner: inline
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
assert_min_rows hackernews 40000000
assert_fresh hackernews update_time '15 MINUTE'
assert_fresh hackernews_changes update_time '15 MINUTE'
assert_fresh hackernews_top update_time '15 MINUTE'
assert_fresh hackernews_user_changes update_time '1 HOUR'
assert_min_rows hackernews_changes 100000000
assert_min_rows hackernews_user_changes 32000000
assert_min_rows hackernews_top 11000000
# The ids are dense: the API has an item for all but a few dozen of the 51 million, deleted ones
# included. This used to accept 90% on the belief that the rest were null, and that hid four
# million real items the published history lacked, found on 2026-12-22 (see play/run.sh). The
# daemon only fetches what the feed names, so an outage leaves holes that this has to see.
assert_query "items are dense: >99.9% of ids up to max(id) present" "
    SELECT uniqExact(id) > 0.999 * max(id) FROM \`$DB\`.hackernews"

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
