-- Triangle-free graphs, and how many edges one can have.
--
-- Mantel's theorem of 1907, the first result in extremal graph theory: a triangle-free graph on
-- n vertices has at most n²/4 edges, and the only one that achieves it is the complete
-- bipartite graph with the sides as equal as possible. For n = 11 that is 30 edges and K(5,6).
SELECT n,
       count() AS triangle_free,
       max(edges) AS most_edges,
       intDiv(n * n, 4) AS mantel_bound,
       countIf(edges = most_edges) AS extremal_graphs,
       argMax(g6, edges) AS the_extremal_one
FROM small_graphs
WHERE triangles = 0
GROUP BY n
ORDER BY n;
