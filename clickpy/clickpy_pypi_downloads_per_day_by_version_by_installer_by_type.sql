-- Downloads per project, version, day, installer (pip, uv, poetry, bandersnatch, ...) and file type.
--
-- type is in the sort key here and is not in ClickPy's: there the table sums on
-- (project, version, date, installer), so merging two rows that differ only in type keeps one of
-- the two types and adds the counts together.
--
-- Built here from clickpy_pypi with the same GROUP BY as ClickPy's materialized view of the same
-- name, unit by unit as the raw rows arrive, so it always agrees with clickpy_pypi exactly. A
-- SummingMergeTree: rows with the same key may not have been merged yet, so read it with sum(count).
ATTACH TABLE datasets.clickpy_pypi_downloads_per_day_by_version_by_installer_by_type UUID '3fd52299-9629-5f00-b22d-6b820c62e3fd'
(
    project String,
    version String,
    date Date,
    installer LowCardinality(String),
    type LowCardinality(String),
    count Int64
)
ENGINE = SummingMergeTree
ORDER BY (project, version, date, installer, type)
SETTINGS disk = 'datasets', refresh_parts_interval = 86400;
