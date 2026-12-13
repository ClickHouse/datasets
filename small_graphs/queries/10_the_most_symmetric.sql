-- The most symmetric graphs on eleven vertices that are not the obvious ones.
--
-- K11 and its complement have 11! = 39,916,800 automorphisms and are not interesting. Excluding
-- the complete and empty graphs, the next most symmetric are the disjoint unions and complete
-- multipartite graphs - anything with large sets of interchangeable vertices.
--
-- `orbits` is the number of classes of vertices that the group can move between. A graph with
-- one orbit is vertex-transitive: every vertex has the same view of the graph.
SELECT g6, edges, components, automorphisms, orbits,
       regular, girth, diameter, max_clique
FROM small_graphs
WHERE n = 11 AND edges > 0 AND edges < 55
ORDER BY automorphisms DESC, edges
LIMIT 1000;
