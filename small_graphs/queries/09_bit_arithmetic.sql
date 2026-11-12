-- The adjacency matrix is a 55-bit integer, so subgraph questions are bit tests.
--
-- Bit j(j-1)/2 + i is the edge (i,j) for i < j. So the triangle on vertices 0, 1, 2 is bits 0,
-- 1 and 2 - the value 7 - and a graph contains that particular triangle when `bitAnd(code, 7)`
-- is 7. This is not an isomorphism test, it is a test on this specific labelling, which is
-- what makes it a single instruction.
--
-- Counting over a billion rows with no index to help, this is the dataset's full-scan query.
WITH 7 AS triangle_012,
     bitShiftLeft(toUInt64(1), 0) + bitShiftLeft(toUInt64(1), 1) + bitShiftLeft(toUInt64(1), 3) AS path_0_1_2_3
SELECT n,
       count() AS graphs,
       countIf(bitAnd(code, triangle_012) = triangle_012) AS contains_triangle_012,
       countIf(bitAnd(code, path_0_1_2_3) = path_0_1_2_3) AS contains_that_path,
       countIf(bitAnd(code, 1) = 1) AS vertex_0_adjacent_to_1
FROM small_graphs
WHERE n >= 9
GROUP BY n
ORDER BY n;
