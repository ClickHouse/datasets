-- Downloads per project, version, day and Python minor version (3.12, ...; empty when the installer did not say).
--
-- Built here from clickpy_pypi with the same GROUP BY as ClickPy's materialized view of the same
-- name, unit by unit as the raw rows arrive, so it always agrees with clickpy_pypi exactly. A
-- SummingMergeTree: rows with the same key may not have been merged yet, so read it with sum(count).
ATTACH TABLE datasets.clickpy_pypi_downloads_per_day_by_version_by_python UUID '953c0feb-545c-5466-9dfc-a646e9e933cd'
(
    date Date,
    project String,
    version String,
    python_minor LowCardinality(String),
    count Int64
)
ENGINE = SummingMergeTree
ORDER BY (project, version, date, python_minor)
SETTINGS disk = 'datasets', refresh_parts_interval = 86400;
