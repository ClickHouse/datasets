-- Question 10: sum v3 and count by all six id columns at once. The heaviest of the ten - the key
-- is wide and almost unique, so the aggregation produces nearly as many rows as it reads.
SELECT id1, id2, id3, id4, id5, id6, sum(v3) AS v3, count() AS cnt
FROM h2o_g1_1e9_1e2_0_0
GROUP BY id1, id2, id3, id4, id5, id6
ORDER BY cnt DESC, v3 DESC
LIMIT 1000;
