-- Downloads per gem, version and day.
--
-- Built here from clickgems_downloads, unit by unit as the raw rows arrive, so it always agrees
-- with clickgems_downloads exactly. A SummingMergeTree: rows with the same key may not have been
-- merged yet, so read it with sum(count).
ATTACH TABLE datasets.clickgems_downloads_per_day_by_version UUID '59f6c36b-6302-50be-8bff-543fcd28c9f3'
(
    date Date,
    gem String,
    version String,
    count Int64
)
ENGINE = SummingMergeTree
ORDER BY (gem, version, date)
SETTINGS disk = 'datasets', refresh_parts_interval = 86400;
