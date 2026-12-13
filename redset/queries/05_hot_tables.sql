-- The tables everything touches. read_table_ids is an array per query, so arrayJoin turns the
-- workload into a per-table access count - the thing you would want before deciding what to
-- materialise, sort or cache.
SELECT
    instance_id,
    arrayJoin(read_table_ids) AS table_id,
    count() AS reads,
    uniqExact(feature_fingerprint) AS distinct_shapes
FROM redset_queries
WHERE source = 'provisioned' AND notEmpty(read_table_ids)
GROUP BY instance_id, table_id
ORDER BY reads DESC LIMIT 1000;
