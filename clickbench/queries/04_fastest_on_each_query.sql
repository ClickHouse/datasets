-- The fastest system on each of the 43 queries on c6a.4xlarge, by the newest result of every system.
--
-- Queries are numbered from 0, as on the website.
SELECT
    query - 1 AS query_number,
    argMin(system, hot) AS fastest,
    min(hot) AS seconds,
    round(quantileExact(0.5)(hot), 3) AS median_seconds,
    count() AS systems_that_ran_it
FROM
(
    SELECT system, error, result
    FROM clickbench_results
    WHERE name = 'c6a.4xlarge.json' AND NOT has(tags, 'historical')
    ORDER BY file_date DESC
    LIMIT 1 BY directory
)
ARRAY JOIN
    arrayMap(t -> if(t[2] IS NULL OR t[3] IS NULL, NULL, least(t[2], t[3])), result) AS hot,
    arrayEnumerate(result) AS query
WHERE error = '' AND hot IS NOT NULL
GROUP BY query
ORDER BY query;
