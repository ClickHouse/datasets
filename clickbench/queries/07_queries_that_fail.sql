-- Which of the 43 queries fail most often, by the newest result of every entry.
--
-- A query counts as failed if its cold run did. Queries are numbered from 0, as on the website.
SELECT
    query - 1 AS query_number,
    countIf(timings[1] IS NULL) AS entries_failed,
    round(entries_failed / count(), 3) AS share,
    arraySort(groupUniqArrayIf(directory, timings[1] IS NULL)) AS systems
FROM
(
    SELECT directory, error, result
    FROM clickbench_results
    WHERE NOT has(tags, 'historical')
    ORDER BY file_date DESC
    LIMIT 1 BY directory, name
)
ARRAY JOIN result AS timings, arrayEnumerate(result) AS query
WHERE error = ''
GROUP BY query
ORDER BY entries_failed DESC, query;
