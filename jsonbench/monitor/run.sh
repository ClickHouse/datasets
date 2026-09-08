#!/usr/bin/env bash
# runner: inline
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
assert_min_rows jsonbench 1000000000
assert_query "every event has a did and a kind" "
    SELECT countIf(empty(data.did) OR empty(data.kind)) = 0 FROM \`$DB\`.jsonbench"
assert_query "the window is the one JSONBench published" "
    SELECT min(t) < '2024-11-22' AND max(t) > '2024-12-03' FROM (
        SELECT fromUnixTimestamp64Micro(data.time_us) AS t FROM \`$DB\`.jsonbench)"
assert_query "commits dominate, and posts likes and follows are all present" "
    SELECT countIf(data.kind = 'commit') / count() > 0.9
       AND uniqExactIf(data.commit.collection, data.commit.collection IN
           ('app.bsky.feed.post', 'app.bsky.feed.like', 'app.bsky.graph.follow')) = 3
    FROM \`$DB\`.jsonbench"
assert_query "no event is dated outside the collection window" "
    SELECT countIf(t < '2024-11-01' OR t > '2025-01-01') = 0 FROM (
        SELECT fromUnixTimestamp64Micro(data.time_us) AS t FROM \`$DB\`.jsonbench)"
monitor_finish
