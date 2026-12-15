-- Downloads per gem, version, day and gem platform (the -<platform> suffix of the file; ruby for a
-- pure-Ruby gem).
--
-- Built here from clickgems_downloads, unit by unit as the raw rows arrive, so it always agrees
-- with clickgems_downloads exactly. A SummingMergeTree: rows with the same key may not have been
-- merged yet, so read it with sum(count).
ATTACH TABLE datasets.clickgems_downloads_per_day_by_version_by_platform UUID 'ea8ece84-3e9a-5b29-866d-9fd617b1f3f1'
(
    date Date,
    gem String,
    version String,
    platform LowCardinality(String),
    count Int64
)
ENGINE = SummingMergeTree
ORDER BY (gem, version, date, platform)
SETTINGS disk = 'datasets', refresh_parts_interval = 86400;
