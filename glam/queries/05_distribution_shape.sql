-- The actual distribution, not a summary: the share of samples in each bucket for one metric on
-- the newest nightly. Buckets are strings because categorical metrics bucket by label, so the
-- numeric ones are cast on the way out.
SELECT toFloat64OrNull(b.1) AS bucket, round(b.2, 5) AS density,
       bar(b.2, 0, 0.2, 40) AS shape
FROM (
    SELECT arrayJoin(arrayZip(histogram.bucket, histogram.density)) AS b
    FROM glam_metrics FINAL
    WHERE product = 'fog' AND channel = 'nightly'
      AND metric = 'performance_pageload_load_time'
    ORDER BY build_id DESC LIMIT 1
)
WHERE b.2 > 0 ORDER BY bucket;
