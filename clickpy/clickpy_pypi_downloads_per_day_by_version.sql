-- Downloads per project, version and day.
--
-- Built here from clickpy_pypi with the same GROUP BY as ClickPy's materialized view of the same
-- name, unit by unit as the raw rows arrive, so it always agrees with clickpy_pypi exactly. A
-- SummingMergeTree: rows with the same key may not have been merged yet, so read it with sum(count).
ATTACH TABLE datasets.clickpy_pypi_downloads_per_day_by_version UUID 'df8d860c-e00f-5cff-9a37-ea12534289a5'
(
    date Date,
    project String,
    version String,
    count Int64
)
ENGINE = SummingMergeTree
ORDER BY (project, version, date)
SETTINGS disk = 'datasets', refresh_parts_interval = 86400;
