-- How redundant is protein space? UniRef50 clusters sequences at 50% identity. The largest
-- clusters - one protein family spread across thousands of species - and how many clusters hold
-- a single sequence that resembles nothing else.
SELECT
    identity,
    count() AS clusters,
    countIf(members = 1) AS singletons,
    round(singletons / clusters * 100, 1) AS pct_singletons,
    sum(members) AS sequences,
    max(members) AS largest
FROM datasets.uniref_clusters
GROUP BY identity
ORDER BY identity DESC;
