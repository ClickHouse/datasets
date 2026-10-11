-- Row counts and coverage.
SELECT
    source,
    count() AS queries,
    uniqExact(instance_id) AS instances,
    min(arrival_timestamp) AS first_query,
    max(arrival_timestamp) AS last_query,
    max(retrieved_at) AS retrieved
FROM redset_queries GROUP BY source ORDER BY queries DESC;
