-- Downloads per gem and version, over the whole history.
--
-- Rebuilt whole from clickgems_downloads_per_day* at the end of every load, because a total cannot
-- be split by unit. A SummingMergeTree: rows with the same key may not have been merged yet, so
-- read it with sum(count).
ATTACH TABLE datasets.clickgems_downloads_by_version UUID 'fadf42b6-4b1b-53ec-abfb-b2355fc45b82'
(
    gem String,
    version String,
    count Int64
)
ENGINE = SummingMergeTree
ORDER BY (gem, version)
SETTINGS disk = 'datasets', refresh_parts_interval = 86400;
