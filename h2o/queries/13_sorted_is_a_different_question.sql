-- Why there is a fourth table: the same rows, written in key order.
--
-- Neither table has a sort key - neither definition has an ORDER BY, so ClickHouse keeps the
-- rows as they arrived - but in `_0_1` they arrived sorted by id1 through id6. An engine that
-- notices can aggregate in a single pass with no hash table at all. ClickHouse will do that if
-- it is told the data is in order; `optimize_aggregation_in_order` is the setting, and it has
-- nothing to read it from here, which is the honest situation a benchmark should measure.
--
-- The answers are identical, because it is the same billion rows.
SELECT * FROM (
    SELECT 'sorted' AS variant, id1, sum(v1) AS v1
    FROM h2o_g1_1e9_1e2_0_1 GROUP BY id1
    UNION ALL
    SELECT 'random', id1, sum(v1)
    FROM h2o_g1_1e9_1e2_0_0 GROUP BY id1
)
ORDER BY id1, variant
LIMIT 1000;
