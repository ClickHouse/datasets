-- Downloads per project, version, day and country (ISO 3166-1 alpha-2, resolved by PyPI from the client IP).
--
-- Built here from clickpy_pypi with the same GROUP BY as ClickPy's materialized view of the same
-- name, unit by unit as the raw rows arrive, so it always agrees with clickpy_pypi exactly. A
-- SummingMergeTree: rows with the same key may not have been merged yet, so read it with sum(count).
ATTACH TABLE datasets.clickpy_pypi_downloads_per_day_by_version_by_country UUID '0cdac518-b7e9-5175-954e-b3ff93d351f9'
(
    date Date,
    project String,
    version String,
    country_code LowCardinality(String),
    count Int64
)
ENGINE = SummingMergeTree
ORDER BY (project, version, date, country_code)
SETTINGS disk = 'datasets', refresh_parts_interval = 86400;
