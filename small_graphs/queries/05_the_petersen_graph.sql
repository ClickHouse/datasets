-- Find the Petersen graph without knowing what it looks like.
--
-- It is the unique 3-regular graph on ten vertices with girth five, and it is the standard
-- counterexample to about a dozen plausible conjectures. Asking for those three properties
-- returns exactly one row out of a billion.
--
-- Its automorphism group has order 120 and acts transitively on the vertices, which is the
-- `orbits = 1` - every vertex looks like every other vertex.
SELECT g6, code, edges, girth, diameter, automorphisms, orbits,
       max_clique, max_independent_set, triangles, four_cycles
FROM small_graphs
WHERE n = 10 AND regular = 1 AND max_degree = 3 AND girth = 5;
