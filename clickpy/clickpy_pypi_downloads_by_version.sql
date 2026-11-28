-- Downloads per project and version, all time.
--
-- Built here from clickpy_pypi with the same GROUP BY as ClickPy's materialized view of the same
-- name, unit by unit as the raw rows arrive, so it always agrees with clickpy_pypi exactly. A
-- SummingMergeTree: rows with the same key may not have been merged yet, so read it with sum(count).
ATTACH TABLE datasets.clickpy_pypi_downloads_by_version UUID 'f58a4b48-c55a-5e96-bd4e-d8d03557073a'
(
    project String,
    version String,
    count Int64
)
ENGINE = SummingMergeTree
ORDER BY (project, version)
SETTINGS disk = 'datasets', refresh_parts_interval = 86400;
