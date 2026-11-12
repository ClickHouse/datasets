-- How far apart things are, and how short the shortest cycle is, over all connected graphs on
-- eleven vertices.
--
-- Most connected graphs are very tightly knit: nearly all of the billion have diameter 2 or 3
-- and girth 3, because a graph with that many edges can hardly avoid a triangle. Large girth
-- and large diameter are the rare, structured cases - trees, long cycles, the cages.
SELECT diameter,
       girth,
       count() AS graphs,
       min(edges) AS fewest_edges,
       argMin(g6, edges) AS sparsest
FROM small_graphs
WHERE n = 11 AND components = 1
GROUP BY diameter, girth
ORDER BY diameter, girth;
