-- The cages: for each degree and girth, the smallest regular graph that achieves them.
--
-- A (k,g)-cage is the smallest k-regular graph of girth g. They are rare, beautiful and mostly
-- unique: the (3,5)-cage is the Petersen graph, the (3,6)-cage is the Heawood graph on
-- fourteen vertices - which is past the end of this table - and the (3,4)-cage is the cube.
--
-- `witnesses` is how many graphs achieve the minimum, and the interesting answer is almost
-- always 1.
SELECT max_degree AS k,
       girth AS g,
       min(n) AS smallest,
       countIf(n = smallest) AS witnesses,
       argMin(g6, n) AS example
FROM small_graphs
WHERE regular = 1 AND girth >= 3 AND components = 1 AND max_degree >= 3
GROUP BY k, g
ORDER BY k, g;
