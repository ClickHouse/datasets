-- What is loaded, by year.
--
-- Most of the rows since 2024 are the daily runs of ClickHouse Cloud, which is measured in many sizes.
SELECT
    toYear(file_date) AS year,
    count() AS results,
    countIf(directory = 'clickhouse-cloud') AS clickhouse_cloud,
    uniqExact(directory) AS systems,
    uniqExact(machine) AS machines,
    countIf(has(tags, 'historical')) AS historical,
    countIf(error != '') AS failed
FROM clickbench_results
GROUP BY year
ORDER BY year;
