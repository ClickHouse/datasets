-- The first and the last day each gem was downloaded.
--
-- Rebuilt whole from clickgems_downloads_per_day* at the end of every load, because a total cannot
-- be split by unit. An AggregatingMergeTree whose columns merge by max and min, so read it with
-- max(max_date) and min(min_date).
ATTACH TABLE datasets.clickgems_downloads_max_min UUID '2070ede1-9455-5baa-9d1e-0b8adb59e51d'
(
    gem String,
    max_date SimpleAggregateFunction(max, Date),
    min_date SimpleAggregateFunction(min, Date)
)
ENGINE = AggregatingMergeTree
ORDER BY (gem)
SETTINGS disk = 'datasets', refresh_parts_interval = 86400;
