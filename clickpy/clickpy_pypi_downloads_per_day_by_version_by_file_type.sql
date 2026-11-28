-- Downloads per project, version, day and file type (bdist_wheel, sdist, ...).
--
-- Built here from clickpy_pypi with the same GROUP BY as ClickPy's materialized view of the same
-- name, unit by unit as the raw rows arrive, so it always agrees with clickpy_pypi exactly. A
-- SummingMergeTree: rows with the same key may not have been merged yet, so read it with sum(count).
ATTACH TABLE datasets.clickpy_pypi_downloads_per_day_by_version_by_file_type UUID 'bac9c6a9-02ff-5f0a-892f-c857882ed142'
(
    date Date,
    project String,
    version String,
    type LowCardinality(String),
    count Int64
)
ENGINE = SummingMergeTree
ORDER BY (project, version, date, type)
SETTINGS disk = 'datasets', refresh_parts_interval = 86400;
