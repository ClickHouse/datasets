-- Question 1: sum v1 by id1. The benchmark's simplest group-by, and the one everyone quotes.
-- A billion rows into a hundred groups.
SELECT id1, sum(v1) AS v1
FROM h2o_g1_1e9_1e2_0_0
GROUP BY id1
ORDER BY id1;
