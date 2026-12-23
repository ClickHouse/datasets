-- The trap in testing single bits of the adjacency matrix: they depend on the labelling.
--
-- The labelling is the one nauty's `geng` chose - a canonical form that puts the low-degree
-- vertices first. So a bit test is not an isomorphism-invariant question, and asking one gives
-- a surprising answer:
--
-- exactly one graph on each n has an edge between vertex 0 and vertex 1, and it is the
-- complete graph. In every other graph on n vertices, geng's labelling has arranged for
-- vertex 0 and vertex 1 not to be adjacent.
--
-- Use the bits for what they are: the adjacency matrix of this particular drawing, and
-- `bitCount` for the edge count. For "does this graph contain a triangle", the column is
-- `triangles`, which is about the graph rather than about the labelling.
SELECT n,
       count() AS graphs,
       countIf(bitTest(code, 0)) AS vertex_0_adjacent_to_1,
       any(if(bitTest(code, 0), g6, NULL)) AS which_one,
       max(if(bitTest(code, 0), edges, 0)) AS its_edges,
       intDiv(n * (n - 1), 2) AS all_possible_edges
FROM small_graphs
WHERE n >= 3
GROUP BY n
ORDER BY n;
