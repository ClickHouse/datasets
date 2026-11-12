-- Question 2: sum v1 by id1, id2. Ten thousand groups from two independent hundred-value keys.
SELECT id1, id2, sum(v1) AS v1
FROM h2o_g1_1e9_1e2_0_0
GROUP BY id1, id2
ORDER BY id1, id2;
