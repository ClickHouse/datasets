-- Downloads per gem and month.
--
-- Rebuilt whole from clickgems_downloads_per_day* at the end of every load, because a total cannot
-- be split by unit. A SummingMergeTree: rows with the same key may not have been merged yet, so
-- read it with sum(count).
ATTACH TABLE datasets.clickgems_downloads_per_month UUID '6b78cc50-1a0b-522a-8e10-067dc036e70f'
(
    month Date,
    gem String,
    count Int64
)
ENGINE = SummingMergeTree
ORDER BY (gem, month)
SETTINGS disk = 'datasets', refresh_parts_interval = 86400;
