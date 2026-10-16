-- The shape of the distribution, which is the thing a median hides: what fraction of tests landed
-- in each speed band, for one country, across the years.
SELECT toStartOfYear(date) AS year, bucket_min, bucket_max,
       round(100 * sum(dl_samples_bucket) / sum(sum(dl_samples_bucket)) OVER (PARTITION BY toStartOfYear(date)), 2) AS pct_of_tests
FROM mlab_daily_stats
WHERE scope = 'country' AND scope_id = 'US'
GROUP BY year, bucket_min, bucket_max ORDER BY year, bucket_min;
