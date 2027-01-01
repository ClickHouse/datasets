-- The history of one entry: ClickHouse on c6a.4xlarge.
--
-- This is what the history view of the website draws: the total time of the 43 queries, for the cold
-- run and for the better of the two hot runs. Failed queries are left out of the sums.
SELECT
    file_date,
    round(arraySum(arrayMap(t -> ifNull(t[1], 0), result)), 2) AS cold_seconds,
    round(arraySum(arrayMap(t -> ifNull(least(t[2], t[3]), 0), result)), 2) AS hot_seconds
FROM clickbench_results
WHERE directory = 'clickhouse' AND name = 'c6a.4xlarge.json' AND error = ''
ORDER BY file_date
FORMAT Chart;
