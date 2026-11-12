-- Score the brute-force answer against the published ground truth. It should be 100%.
--
-- This is the shape of every vector-search evaluation: compute a result set, intersect it
-- with the truth, divide by k. Swap the inner query for an approximate method and the same
-- arithmetic gives its recall@10 - which is the only honest way to compare two indexes,
-- because any index can be fast if it is allowed to be wrong.
WITH 1000000 AS n, 20 AS queries,
     truth AS (
         SELECT query_id, groupArray(neighbour) AS theirs
         FROM dino10b_ground_truth
         WHERE subset = n AND query_id < queries
         GROUP BY query_id),
     mine AS (
         SELECT q.id AS query_id,
                arrayMap(x -> x.2,
                         arraySlice(arraySort(groupArray((L2Distance(v.vector, q.vector), v.id))), 1, 10)) AS ours
         FROM dino10b_vectors AS v, dino10b_queries AS q
         WHERE v.id < n AND q.id < queries
         GROUP BY query_id)
SELECT query_id,
       length(arrayIntersect(ours, theirs)) / 10 AS recall_at_10,
       arraySlice(ours, 1, 3) AS my_top_3,
       arraySlice(theirs, 1, 3) AS their_top_3
FROM mine INNER JOIN truth USING (query_id)
ORDER BY query_id;
