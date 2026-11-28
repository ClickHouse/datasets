-- Downloads per project, version, day and operating system (Linux, Windows, Darwin, ...).
--
-- Built here from clickpy_pypi with the same GROUP BY as ClickPy's materialized view of the same
-- name, unit by unit as the raw rows arrive, so it always agrees with clickpy_pypi exactly. A
-- SummingMergeTree: rows with the same key may not have been merged yet, so read it with sum(count).
ATTACH TABLE datasets.clickpy_pypi_downloads_per_day_by_version_by_system UUID '3985cfdc-a6a9-5339-944b-cb6ea73846af'
(
    date Date,
    project String,
    version String,
    system LowCardinality(String),
    count Int64
)
ENGINE = SummingMergeTree
ORDER BY (project, version, date, system)
SETTINGS disk = 'datasets', refresh_parts_interval = 86400;
