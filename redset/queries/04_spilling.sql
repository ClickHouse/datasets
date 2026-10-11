-- Queries that ran out of memory and spilled to disk. Spilling is where a well-behaved workload
-- turns into a slow one, and it is strongly a function of how much was scanned - so this bins by
-- scan size and shows how the spill rate and the tail latency move together.
SELECT
    multiIf(mbytes_scanned < 100, '  <100 MB',
            mbytes_scanned < 1000, '  <1 GB',
            mbytes_scanned < 10000, ' <10 GB',
            mbytes_scanned < 100000, '<100 GB', '>=100 GB') AS scanned,
    count() AS queries,
    round(100 * countIf(mbytes_spilled > 0) / count(), 2) AS pct_spilled,
    round(quantile(0.5)(execution_duration_ms)) AS median_ms,
    round(quantile(0.99)(execution_duration_ms)) AS p99_ms
FROM redset_queries
WHERE mbytes_scanned IS NOT NULL AND query_type = 'select'
GROUP BY scanned ORDER BY min(mbytes_scanned);
