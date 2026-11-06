-- Firefox's own page-load time across nightlies, from Mozilla's percentiles rather than from the
-- histogram: these are computed over the whole client population before aggregation, so they are
-- not recoverable from the binned distribution.
SELECT build_id, version, total_users,
       round(p50 / 1e6, 1) AS p50_ms,
       round(p75 / 1e6, 1) AS p75_ms,
       round(p95 / 1e6, 1) AS p95_ms,
       round(p99 / 1e6, 1) AS p99_ms
FROM glam_metrics FINAL
WHERE product = 'fog' AND channel = 'nightly'
  AND metric = 'performance_pageload_load_time' AND p50 IS NOT NULL
ORDER BY build_id DESC LIMIT 1000;
