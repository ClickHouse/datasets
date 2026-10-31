-- Faceting: group the whole corpus by service, filtered by text. The aggregation the benchmark
-- uses to show that an FTS filter feeds a GROUP BY rather than just a row fetch.
SELECT ServiceName, count() AS matches
FROM datasets.textbench
WHERE hasAnyTokens(Body, ['error', 'exception', 'failed', 'timeout', 'refused'])
GROUP BY ServiceName
ORDER BY matches DESC;
