-- Downloads per gem and day.
--
-- Built here from clickgems_downloads, unit by unit as the raw rows arrive, so it always agrees
-- with clickgems_downloads exactly. A SummingMergeTree: rows with the same key may not have been
-- merged yet, so read it with sum(count).
ATTACH TABLE datasets.clickgems_downloads_per_day UUID '95c01579-2af7-53ba-84f7-f5b7c00299d0'
(
    date Date,
    gem String,
    count Int64
)
ENGINE = SummingMergeTree
ORDER BY (gem, date)
SETTINGS disk = 'datasets', refresh_parts_interval = 86400;
