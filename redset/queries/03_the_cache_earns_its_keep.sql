-- The result cache, by instance. A cached query answers in roughly nothing, so the interesting
-- number is not the hit rate alone but the execution time it avoided - estimated by charging each
-- hit the median cost of its own shape.
SELECT
    source,
    count() AS queries,
    countIf(was_cached) AS cache_hits,
    round(100 * countIf(was_cached) / count(), 2) AS hit_pct,
    round(quantile(0.5)(execution_duration_ms)) AS median_ms_all,
    round(quantile(0.5)(execution_duration_ms) FILTER (WHERE was_cached)) AS median_ms_cached
FROM redset_queries
GROUP BY source;
