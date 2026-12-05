-- The collector's own account of itself, one row per spool period (about five minutes): what it
-- asked Docker Hub, what it got, and what it could not see.
--
-- The thing to watch is feed_gap_seconds. The live feed shows the 200 most recent pushes; when
-- more than that happen between two polls, the pushes in between are not in docker_hub_updates,
-- and this column says for how long.
ATTACH TABLE datasets.docker_hub_collector UUID '87f8daa4-210b-5b6c-a819-1a4c9a21ecc9'
(
    period_end DateTime('UTC'),
    seconds UInt32,
    requests Map(LowCardinality(String), UInt32) COMMENT 'by kind: feed, tags, layers, namespace, btags (backfill tags)',
    http_429 UInt32,
    errors UInt32,
    updates UInt32 COMMENT 'rows written to docker_hub_updates',
    tags UInt32,
    layers UInt32,
    repositories UInt32,
    feed_gap_seconds Float64 COMMENT 'time span of pushes the feed moved past between two polls',
    queued Map(LowCardinality(String), UInt64) COMMENT 'work waiting at period end, by kind',
    pid UInt32
)
ENGINE = ReplacingMergeTree
ORDER BY (period_end, pid)
SETTINGS disk = 'datasets', refresh_parts_interval = 300;
