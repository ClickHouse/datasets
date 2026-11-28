-- Downloads per project and calendar month, the whole history. ClickPy's own table of this name keeps a
-- rolling six months; this one does not drop anything.
--
-- Built here from clickpy_pypi with the same GROUP BY as ClickPy's materialized view of the same
-- name, unit by unit as the raw rows arrive, so it always agrees with clickpy_pypi exactly. A
-- SummingMergeTree: rows with the same key may not have been merged yet, so read it with sum(count).
ATTACH TABLE datasets.clickpy_pypi_downloads_per_month UUID '36af1de3-0905-5f62-9677-ff65f42ee744'
(
    month Date,
    project String,
    count Int64
)
ENGINE = SummingMergeTree
ORDER BY (project, month)
SETTINGS disk = 'datasets', refresh_parts_interval = 86400;
