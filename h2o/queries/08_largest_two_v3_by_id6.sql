-- Question 8: the largest two v3 in each id6 group. A top-N-per-group over ten million groups,
-- which in SQL is a window function and in ClickHouse is cheaper as an array.
--
-- `groupArray` of every value and then a sort would be a hundred values a group; `topK` is
-- approximate. Sorting the array and slicing two off it is exact and is what the benchmark's
-- own ClickHouse script does.
SELECT id6, arrayJoin(arraySlice(arrayReverseSort(groupArray(v3)), 1, 2)) AS v3
FROM (SELECT id6, v3 FROM h2o_g1_1e9_1e2_0_0)
GROUP BY id6
ORDER BY v3 DESC
LIMIT 20;
