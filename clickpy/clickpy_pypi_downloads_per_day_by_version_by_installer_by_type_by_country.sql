-- Downloads per project, version, day, installer, file type and country.
--
-- Built here from clickpy_pypi with the same GROUP BY as ClickPy's materialized view of the same
-- name, unit by unit as the raw rows arrive, so it always agrees with clickpy_pypi exactly. A
-- SummingMergeTree: rows with the same key may not have been merged yet, so read it with sum(count).
ATTACH TABLE datasets.clickpy_pypi_downloads_per_day_by_version_by_installer_by_type_by_country UUID '3f8148d9-6fa1-5528-bccc-44fa67bc4f1b'
(
    project String,
    version String,
    date Date,
    installer LowCardinality(String),
    type LowCardinality(String),
    country_code LowCardinality(String),
    count Int64
)
ENGINE = SummingMergeTree
ORDER BY (project, version, date, country_code, installer, type)
SETTINGS disk = 'datasets', refresh_parts_interval = 86400;
