#!/usr/bin/env bash
# runner: inline
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
assert_min_rows bluesky_car_records 1000000
assert_min_rows bluesky_car_repos 10000
assert_query "most repositories were mirrored without error" "
    SELECT countIf(notEmpty(error)) / count() < 0.05 FROM \`$DB\`.bluesky_car_repos FINAL"
# Records stream in before the chunk's manifest rows do, so while a populate is running the repositories
# in flight are legitimately unclaimed - 3% of a million-row sample at 600 k repositories, and a
# shrinking share as the mirror grows. Anything much larger means manifest rows are being lost.
assert_query "almost every record belongs to a repository we recorded" "
    SELECT countIf(p.did = '') / count() < 0.1 FROM (
        SELECT did FROM \`$DB\`.bluesky_car_records LIMIT 1000000
    ) AS r LEFT JOIN \`$DB\`.bluesky_car_repos AS p USING (did)"
assert_query "the usual collections are all present" "
    SELECT uniqExactIf(collection, collection IN ('app.bsky.feed.post', 'app.bsky.feed.like',
        'app.bsky.graph.follow', 'app.bsky.actor.profile')) = 4 FROM \`$DB\`.bluesky_car_records"
# Not a uniqueness check: the table is a ReplacingMergeTree precisely because a repository can be
# fetched twice, and merges are capped at 2 GiB, so duplicate keys survive between parts indefinitely.
# What matters is that they stay a small minority; FINAL, or an argMax, gives the exact answer.
assert_query "duplicate keys stay a small minority" "
    SELECT (count() - uniqExact((did, collection, rkey))) / count() < 0.15
    FROM \`$DB\`.bluesky_car_records"
assert_query "posts carry text and a plausible date" "
    SELECT countIf(empty(record.text::String)) / count() < 0.05
       AND countIf(created_at < '2022-11-01' OR created_at > now() + INTERVAL 1 DAY) / count() < 0.01
    FROM \`$DB\`.bluesky_car_records WHERE collection = 'app.bsky.feed.post'"
monitor_finish
