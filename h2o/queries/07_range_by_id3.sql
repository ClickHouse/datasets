-- Question 7: max(v1) - min(v2) by id3. Ten million groups, and the answer is almost always 4:
-- v1 is drawn from 1..5 and v2 from 1..15, and with a hundred rows in a group both extremes
-- turn up nearly every time.
SELECT id3, max(v1) - min(v2) AS range_v1_v2
FROM h2o_g1_1e9_1e2_0_0
GROUP BY id3
ORDER BY range_v1_v2 DESC
LIMIT 1000;
