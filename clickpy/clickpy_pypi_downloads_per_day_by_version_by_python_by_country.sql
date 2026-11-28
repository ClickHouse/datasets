-- Downloads per project, version, day, Python minor version and country.
--
-- Built here from clickpy_pypi with the same GROUP BY as ClickPy's materialized view of the same
-- name, unit by unit as the raw rows arrive, so it always agrees with clickpy_pypi exactly. A
-- SummingMergeTree: rows with the same key may not have been merged yet, so read it with sum(count).
ATTACH TABLE datasets.clickpy_pypi_downloads_per_day_by_version_by_python_by_country UUID 'aff3fa06-630a-54dd-8b9d-224f8f26a69c'
(
    date Date,
    project String,
    version String,
    python_minor LowCardinality(String),
    country_code LowCardinality(String),
    count Int64
)
ENGINE = SummingMergeTree
ORDER BY (project, version, date, country_code, python_minor)
SETTINGS disk = 'datasets', refresh_parts_interval = 86400;
