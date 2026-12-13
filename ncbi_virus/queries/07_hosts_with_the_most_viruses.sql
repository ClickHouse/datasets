-- Which hosts carry the most distinct virus species in the record? Partly biology, mostly where
-- people have looked: humans, model organisms, livestock, and the bats and mosquitoes that
-- surveillance programmes sample.
SELECT
    host,
    uniqExact(species) AS virus_species,
    uniqExact(family) AS families,
    count() AS sequences
FROM datasets.ncbi_virus
WHERE host != '' AND species != ''
GROUP BY host
ORDER BY virus_species DESC
LIMIT 1000;
