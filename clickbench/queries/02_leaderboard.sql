-- The hot-run leaderboard on c6a.4xlarge, by the formula of the website.
--
-- The newest result of every system counts. The time of a query is the better of the two hot runs, and it is
-- compared with the best system on that query, with 10 ms added to both. A failed query counts as
-- twice the slowest query of the system, and at least 600 seconds. The score is the geometric mean of the
-- ratios: 1 would be the fastest on every query.
WITH
    latest AS
    (
        SELECT directory, system, file_date, tags, error,
            arrayMap(t -> if(t[2] IS NULL OR t[3] IS NULL, NULL, least(t[2], t[3])), result) AS hot
        FROM clickbench_results
        WHERE name = 'c6a.4xlarge.json' AND NOT has(tags, 'historical')
        ORDER BY file_date DESC
        LIMIT 1 BY directory
    ),
    times AS
    (
        SELECT directory, system, file_date, query, time,
            2 * greatest(300, arrayMax(arrayMap(t -> ifNull(t, 0), hot))) AS penalty,
            min(time) OVER (PARTITION BY query) AS best
        FROM latest
        ARRAY JOIN hot AS time, arrayEnumerate(hot) AS query
        WHERE error = ''
    )
SELECT
    system,
    file_date,
    round(exp(avg(log((0.01 + ifNull(time, penalty)) / (0.01 + best)))), 2) AS score,
    round(sum(time), 2) AS total_seconds,
    countIf(time IS NULL) AS failed_queries
FROM times
WHERE best IS NOT NULL
GROUP BY directory, system, file_date
ORDER BY score, system
LIMIT 1000;
