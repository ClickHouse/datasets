-- Compilation as a share of the whole. Redshift compiles query plans to C++ and caches the
-- result, so a cold shape pays a large one-off cost; this is how often that cost dominates, which
-- is invisible in any benchmark that runs the same query a hundred times after a warm-up.
SELECT
    round(100 * countIf(compile_duration_ms > execution_duration_ms) / count(), 2) AS pct_compile_dominated,
    round(quantile(0.5)(compile_duration_ms)) AS median_compile_ms,
    round(quantile(0.99)(compile_duration_ms)) AS p99_compile_ms,
    round(quantile(0.5)(execution_duration_ms)) AS median_exec_ms
FROM redset_queries
WHERE compile_duration_ms IS NOT NULL AND NOT was_cached;
