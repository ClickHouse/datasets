-- The shape of the eleven-vertex catalogue: how many graphs have each number of edges.
--
-- It is symmetric, because complementing a graph is a bijection that turns e edges into
-- 55 - e. The peak is at 27 and 28 edges and it is sharp - a third of all graphs on eleven
-- vertices have between 25 and 30 of the 55 possible edges.
SELECT edges,
       count() AS graphs,
       countIf(components = 1) AS connected,
       round(100 * count() / (SELECT count() FROM small_graphs WHERE n = 11), 3) AS pct
FROM small_graphs
WHERE n = 11
GROUP BY edges
ORDER BY edges;
