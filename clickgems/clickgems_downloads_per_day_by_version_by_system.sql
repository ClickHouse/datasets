-- Downloads per gem, version, day and the operating system the client reported
-- (user_agent.platform.os).
--
-- Built here from clickgems_downloads, unit by unit as the raw rows arrive, so it always agrees
-- with clickgems_downloads exactly. A SummingMergeTree: rows with the same key may not have been
-- merged yet, so read it with sum(count).
ATTACH TABLE datasets.clickgems_downloads_per_day_by_version_by_system UUID 'dbf44bed-1b3e-5601-a80e-53dcee83385d'
(
    date Date,
    gem String,
    version String,
    system LowCardinality(String),
    count Int64
)
ENGINE = SummingMergeTree
ORDER BY (gem, version, date, system)
SETTINGS disk = 'datasets', refresh_parts_interval = 86400;
