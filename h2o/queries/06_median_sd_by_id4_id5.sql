-- Question 6: median and standard deviation of v3 by id4, id5. The first of the advanced
-- questions, and the first that cannot be answered with a running total: an exact median needs
-- every value of the group kept.
--
-- `medianExact`, not `median`. ClickHouse's `median` is `quantileTJ`, an approximation with a
-- reservoir, and it would be answering an easier question than the other engines are.
SELECT id4, id5, medianExact(v3) AS median_v3, stddevPop(v3) AS sd_v3
FROM h2o_g1_1e9_1e2_0_0
GROUP BY id4, id5
ORDER BY id4, id5
LIMIT 1000;
