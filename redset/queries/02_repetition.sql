-- How repetitive real workloads are. feature_fingerprint is a hash of the query shape, so this
-- counts distinct shapes against total executions. Most instances run a small number of shapes
-- over and over, which is the finding that makes workload forecasting and plan caching worth
-- doing at all.
SELECT
    source,
    instance_id,
    count() AS executions,
    uniqExact(feature_fingerprint) AS distinct_shapes,
    round(count() / uniqExact(feature_fingerprint), 1) AS repeats_per_shape
FROM redset_queries
WHERE feature_fingerprint != ''
GROUP BY source, instance_id
HAVING executions > 100000
ORDER BY repeats_per_shape DESC LIMIT 1000;
