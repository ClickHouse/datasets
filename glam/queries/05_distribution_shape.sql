-- The actual distribution, not a summary: the share of samples in each bucket for one metric on
-- the newest nightly. Buckets are strings because categorical metrics bucket by label, so the
-- numeric ones are cast on the way out; this metric's are in nanoseconds, shown as milliseconds.
-- The row is picked first and unfolded after: an arrayJoin beside the LIMIT 1 would run before it,
-- and leave one bucket instead of one build.
SELECT round(toFloat64OrNull(b.1) / 1e6, 3) AS bucket_ms, round(b.2, 5) AS density,
       bar(b.2, 0, 0.06, 40) AS shape
FROM (
    SELECT histogram.bucket AS buckets, histogram.density AS densities
    FROM glam_metrics FINAL
    WHERE product = 'fog' AND channel = 'nightly'
      AND metric = 'performance_pageload_load_time'
    ORDER BY build_id DESC, version DESC LIMIT 1
)
ARRAY JOIN arrayZip(buckets, densities) AS b
WHERE b.2 > 0 ORDER BY toFloat64OrNull(b.1);
