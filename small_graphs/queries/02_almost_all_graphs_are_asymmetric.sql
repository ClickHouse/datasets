-- Erdős and Rényi, 1963: almost every graph has no symmetry at all.
--
-- An automorphism is a relabelling of the vertices that leaves the graph unchanged. Every graph
-- has the identity; a graph whose only automorphism is the identity is called asymmetric, and
-- the theorem says the fraction of asymmetric graphs on n vertices tends to 1.
--
-- You can watch it happen. There are no asymmetric graphs at all on two to five vertices; at
-- six there are eight of the 156, at nine it crosses half, and at eleven 805,364,776 of the
-- 1,018,997,864 - 79% - have no symmetry. This is also the reason the number of unlabelled
-- graphs is so close to 2^C(n,2)/n!: nearly every labelled graph has n! distinct labellings.
SELECT n,
       count() AS graphs,
       countIf(automorphisms = 1) AS asymmetric,
       round(100 * countIf(automorphisms = 1) / count(), 2) AS pct,
       max(automorphisms) AS most_symmetric
FROM small_graphs
GROUP BY n
ORDER BY n;
