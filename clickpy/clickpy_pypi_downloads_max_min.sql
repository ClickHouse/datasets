-- The first and the last day each project was downloaded.
--
-- Built here from clickpy_pypi, as ClickPy's materialized view of the same name builds it. An
-- AggregatingMergeTree whose columns merge by max and min, so rows of one project that have not
-- been merged yet still give the right answer through max(max_date) and min(min_date).
ATTACH TABLE datasets.clickpy_pypi_downloads_max_min UUID '6dc2e223-a8db-5697-a91b-e1250b4b98bf'
(
    project String,
    max_date SimpleAggregateFunction(max, Date),
    min_date SimpleAggregateFunction(min, Date)
)
ENGINE = AggregatingMergeTree
ORDER BY project
SETTINGS disk = 'datasets', refresh_parts_interval = 86400;
