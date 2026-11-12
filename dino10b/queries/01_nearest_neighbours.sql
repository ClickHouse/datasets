-- The benchmark's question, asked exactly: the ten nearest neighbours of a query vector.
--
-- Brute force over the first million vectors. No index, no approximation - just 1024
-- multiply-accumulates a row, a million times, which ClickHouse does in a couple of seconds
-- and which is the number every approximate method is trying to beat.
--
-- Change `1000000` for any of the sixteen published scales and the answers stay comparable,
-- because the subsets are prefixes of the same id order.
SELECT v.id AS id,
       round(L2Distance(v.vector, q.vector), 3) AS distance
FROM dino10b_vectors AS v, dino10b_queries AS q
WHERE q.id = 0 AND v.id < 1000000
ORDER BY distance
LIMIT 10;
