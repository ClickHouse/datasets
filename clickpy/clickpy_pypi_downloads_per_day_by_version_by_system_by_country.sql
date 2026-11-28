-- Downloads per project, version, day, operating system and country.
--
-- Built here from clickpy_pypi with the same GROUP BY as ClickPy's materialized view of the same
-- name, unit by unit as the raw rows arrive, so it always agrees with clickpy_pypi exactly. A
-- SummingMergeTree: rows with the same key may not have been merged yet, so read it with sum(count).
ATTACH TABLE datasets.clickpy_pypi_downloads_per_day_by_version_by_system_by_country UUID '2dd43bfd-2c37-5cb3-ac85-fd13b66dc090'
(
    date Date,
    project String,
    version String,
    system LowCardinality(String),
    country_code LowCardinality(String),
    count Int64
)
ENGINE = SummingMergeTree
ORDER BY (project, version, date, country_code, system)
SETTINGS disk = 'datasets', refresh_parts_interval = 86400;
