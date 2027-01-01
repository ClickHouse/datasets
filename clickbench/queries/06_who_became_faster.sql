-- How each entry changed from its first result to its newest one on the same machine.
--
-- The ratio is the geometric mean over the queries that succeeded in both, with 10 ms added to each time.
WITH arrayMap(t -> least(t[2], t[3]), result) AS hot
SELECT
    directory,
    name,
    min(file_date) AS first_date,
    max(file_date) AS last_date,
    count() AS results,
    round(exp(arrayAvg(arrayMap(x -> assumeNotNull(x), arrayFilter(x -> x IS NOT NULL,
        arrayMap((a, b) -> log((a + 0.01) / (b + 0.01)), argMin(hot, file_date), argMax(hot, file_date)))))), 2) AS times_faster
FROM clickbench_results
WHERE error = '' AND NOT has(tags, 'historical') AND directory != 'clickhouse-cloud'
GROUP BY directory, name
HAVING last_date >= first_date + 180
ORDER BY times_faster DESC, directory, name
LIMIT 1000;
