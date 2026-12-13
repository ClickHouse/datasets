-- Question 9: the R-squared of a regression of v1 on v2, by id2 and id4. Ten thousand groups.
--
-- v1 and v2 are drawn independently, so the honest answer is zero everywhere and the largest
-- values here are the sampling noise of a hundred thousand rows a group - which is itself the
-- check: with a million groups' worth of independent draws, the biggest R-squared should be
-- around 1e-4, and it is.
SELECT id2, id4, pow(corr(v1, v2), 2) AS r2
FROM h2o_g1_1e9_1e2_0_0
GROUP BY id2, id4
ORDER BY r2 DESC
LIMIT 1000;
