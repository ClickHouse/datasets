-- One row per second that each query was alive: 801,891,730 of them across the fourteen days.
--
-- snowset_queries says a query started at T and ended at T+37s. This table has already done the
-- expansion - thirty-eight rows, one per second. That turns "how many queries were running at
-- 14:44:02" and "what did this warehouse's concurrency look like over the fortnight" into a
-- straight GROUP BY instead of an interval join against seventy million rows, which is why
-- Snowflake published it separately.
--
-- Upstream calls the file the "time-series explosion". It carries no measurements of its own; join
-- to snowset_queries on query_id for anything beyond "was it running".
ATTACH TABLE datasets.snowset_query_seconds UUID '3f234ea1-bb84-59c7-a282-f619e8645c0f'
(
    -- Delta is the point of the sort key here: within a second there are thousands of rows, and
    -- the column climbs by one over the whole table.
    sec DateTime('UTC') CODEC(Delta(4), ZSTD(3)),
    query_id UInt64,
    retrieved_at DateTime
)
ENGINE = ReplacingMergeTree(retrieved_at)
ORDER BY (sec, query_id)
SETTINGS disk = 'datasets', refresh_parts_interval = 43200;
