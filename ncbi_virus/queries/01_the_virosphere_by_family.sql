-- The virosphere as GenBank has sampled it: sequences, distinct species and total bases per
-- family. A handful of human pathogens dominate the record - Coronaviridae alone is most of it.
SELECT
    family,
    count() AS sequences,
    uniqExact(species) AS species,
    formatReadableQuantity(sum(length)) AS bases,
    round(countIf(completeness = 'complete') / count() * 100, 1) AS pct_complete,
    topK(3)(host) AS main_hosts
FROM datasets.ncbi_virus
WHERE family != ''
GROUP BY family
ORDER BY sequences DESC
LIMIT 1000;
