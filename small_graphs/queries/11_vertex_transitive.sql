-- Vertex-transitive graphs: every vertex looks exactly like every other.
--
-- `orbits = 1` says the automorphism group can carry any vertex to any other, so there is no
-- distinguished vertex to speak of. They are rare and they get rarer - a vanishing fraction of
-- all graphs - and they are where the interesting constructions live: cycles, complete graphs,
-- complete bipartite graphs with equal sides, the Petersen graph, circulants, Cayley graphs.
--
-- Every vertex-transitive graph is regular, and the table agrees. The reverse is wildly false:
-- most regular graphs have no symmetry at all.
-- The output column is not called `regular`: an alias that repeats the name of the column it
-- is computed from shadows that column for the rest of the SELECT, and the next line would
-- then be comparing a count to zero.
SELECT n,
       countIf(orbits = 1) AS vertex_transitive,
       countIf(regular = 1) AS regular_graphs,
       countIf(orbits = 1 AND regular = 0) AS transitive_but_not_regular,
       round(1e6 * countIf(orbits = 1) / count(), 3) AS per_million
FROM small_graphs
GROUP BY n
ORDER BY n;
