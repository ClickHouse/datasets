-- Question 3: sum v1 and mean v3 by id3 - ten million groups, which is where the hash table stops
-- fitting in cache and the engine's aggregation strategy starts to matter.
--
-- Ordered by the sum rather than by the key, because ten million rows of output is not something
-- to read; the interesting part is the spread, and with a hundred rows per group it is narrow.
SELECT id3, sum(v1) AS v1, avg(v3) AS v3
FROM h2o_g1_1e9_1e2_0_0
GROUP BY id3
ORDER BY v1 DESC
LIMIT 1000;
