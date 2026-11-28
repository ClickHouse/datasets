-- Downloads per project, all time. The cheapest way to rank projects.
--
-- Built here from clickpy_pypi with the same GROUP BY as ClickPy's materialized view of the same
-- name, unit by unit as the raw rows arrive, so it always agrees with clickpy_pypi exactly. A
-- SummingMergeTree: rows with the same key may not have been merged yet, so read it with sum(count).
ATTACH TABLE datasets.clickpy_pypi_downloads UUID 'c775019a-08ae-5f47-9ab7-f533fff11a29'
(
    project String,
    count Int64
)
ENGINE = SummingMergeTree
ORDER BY project
SETTINGS disk = 'datasets', refresh_parts_interval = 86400;
