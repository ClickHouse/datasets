-- Downloads per project and day.
--
-- Built here from clickpy_pypi with the same GROUP BY as ClickPy's materialized view of the same
-- name, unit by unit as the raw rows arrive, so it always agrees with clickpy_pypi exactly. A
-- SummingMergeTree: rows with the same key may not have been merged yet, so read it with sum(count).
ATTACH TABLE datasets.clickpy_pypi_downloads_per_day UUID '67b96825-40eb-5dcc-a87c-c16b48a56b08'
(
    date Date,
    project String,
    count Int64
)
ENGINE = SummingMergeTree
ORDER BY (project, date)
SETTINGS disk = 'datasets', refresh_parts_interval = 86400;
