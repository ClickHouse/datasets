-- Question 5: sum of v1, v2 and v3 by id6 - ten million integer groups, three aggregates.
SELECT id6, sum(v1) AS v1, sum(v2) AS v2, sum(v3) AS v3
FROM h2o_g1_1e9_1e2_0_0
GROUP BY id6
ORDER BY v3 DESC
LIMIT 1000;
