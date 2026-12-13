-- Which metrics got worse. For every timing metric, compare its p95 on the newest build against
-- the median p95 of the twenty before it - which is the question GLAM's dashboard exists for,
-- asked across every metric at once instead of one at a time.
WITH ranked AS (
    SELECT metric, build_id, p95,
           row_number() OVER (PARTITION BY metric ORDER BY build_id DESC) AS rn
    FROM glam_metrics FINAL
    WHERE product = 'fog' AND channel = 'nightly' AND metric_type = 'timing_distribution'
      AND p95 IS NOT NULL AND p95 > 0
)
SELECT metric,
       round(anyIf(p95, rn = 1) / 1e6, 2) AS newest_p95_ms,
       round(medianIf(p95, rn BETWEEN 2 AND 21) / 1e6, 2) AS baseline_p95_ms,
       round(100 * (anyIf(p95, rn = 1) - medianIf(p95, rn BETWEEN 2 AND 21))
             / medianIf(p95, rn BETWEEN 2 AND 21), 1) AS pct_change
FROM ranked GROUP BY metric
HAVING baseline_p95_ms > 0 AND count() > 10
ORDER BY pct_change DESC LIMIT 1000;
