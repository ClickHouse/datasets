-- The same Gecko metric on desktop and on Android. Both products report the shared gecko
-- metrics, so this is one engine measured on two very different populations of hardware.
SELECT metric, product,
       uniqExact(build_id) AS builds,
       round(median(p50) / 1e6, 2) AS median_p50_ms,
       round(median(p95) / 1e6, 2) AS median_p95_ms,
       formatReadableQuantity(max(total_users)) AS peak_clients
FROM glam_metrics FINAL
WHERE metric_type = 'timing_distribution' AND channel = 'nightly' AND p50 IS NOT NULL
GROUP BY metric, product
HAVING uniqExact(product) > 0
ORDER BY metric, product LIMIT 1000;
