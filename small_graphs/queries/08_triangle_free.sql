-- Triangle-free graphs, and how many edges one can have.
--
-- Mantel's theorem of 1907, the first result in extremal graph theory: a triangle-free graph on
-- n vertices has at most n²/4 edges, and the only graph that achieves it is the complete
-- bipartite graph with the sides as equal as possible. For n = 11 that is 30 edges and K(5,6).
--
-- The bound is `intDiv(n * n, 4)` and the measured maximum is beside it; they agree on every
-- row, which is Mantel's theorem checked against a billion graphs rather than proved.
WITH extremal AS (
    SELECT n, max(edges) AS most_edges
    FROM small_graphs WHERE triangles = 0 GROUP BY n
)
SELECT e.n AS n,
       (SELECT count() FROM small_graphs WHERE triangles = 0 AND n = e.n) AS triangle_free,
       e.most_edges AS most_edges,
       intDiv(e.n * e.n, 4) AS mantel_bound,
       e.most_edges = mantel_bound AS mantel_holds,
       count() AS extremal_graphs,
       any(g.g6) AS the_extremal_one
FROM small_graphs AS g
INNER JOIN extremal AS e ON e.n = g.n AND e.most_edges = g.edges
WHERE g.triangles = 0
GROUP BY n, most_edges, mantel_bound
ORDER BY n;
