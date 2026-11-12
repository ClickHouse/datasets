-- Question 4: mean of v1, v2 and v3 by id4 - the integer twin of id1, so a hundred groups again,
-- this time keyed on a number rather than a string.
SELECT id4, avg(v1) AS v1, avg(v2) AS v2, avg(v3) AS v3
FROM h2o_g1_1e9_1e2_0_0
GROUP BY id4
ORDER BY id4;
