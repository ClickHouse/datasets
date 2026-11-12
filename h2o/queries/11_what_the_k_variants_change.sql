-- Why there are three tables of the same billion rows: the number of groups is the variable.
--
-- Same question - sum v1 by id1 - against K = 100, 10 and 2. The rows read are identical and
-- only the width of the hash table changes, so the difference in time is the cost of grouping
-- and nothing else. Engines that parallelise aggregation by partitioning on the key lose at
-- K = 2, where there is nothing to partition.
--
-- The UNION is wrapped in a subquery because an ORDER BY written after the last branch binds
-- to that branch alone, not to the union of all three.
SELECT * FROM (
    SELECT 'K = 100' AS variant, count() AS groups, sum(v1) AS total
    FROM (SELECT id1, sum(v1) AS v1 FROM h2o_g1_1e9_1e2_0_0 GROUP BY id1)
    UNION ALL
    SELECT 'K = 10', count(), sum(v1)
    FROM (SELECT id1, sum(v1) AS v1 FROM h2o_g1_1e9_1e1_0_0 GROUP BY id1)
    UNION ALL
    SELECT 'K = 2', count(), sum(v1)
    FROM (SELECT id1, sum(v1) AS v1 FROM h2o_g1_1e9_2e0_0_0 GROUP BY id1)
)
ORDER BY groups DESC;
