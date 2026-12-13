-- Outbreak-shaped clusters: SNP clusters of Listeria that contain both clinical isolates and food or
-- environmental ones collected within the same two years - the pattern that links an illness to a
-- source.
SELECT
    c.cluster,
    countIf(i.source_type = 'clinical') AS clinical,
    countIf(i.source_type = 'environmental/other') AS environmental,
    groupUniqArray(5)(i.isolation_source) AS sources,
    groupUniqArray(3)(i.country) AS countries,
    min(i.collection_year) AS first_year,
    max(i.collection_year) AS last_year
FROM datasets.pathogen_clusters AS c
INNER JOIN datasets.pathogen_isolates AS i ON i.organism_group = c.organism_group AND i.target_acc = c.target_acc
WHERE c.organism_group = 'Listeria'
GROUP BY c.cluster
HAVING clinical >= 3 AND environmental >= 3 AND last_year - first_year <= 2
ORDER BY clinical + environmental DESC
LIMIT 1000;
