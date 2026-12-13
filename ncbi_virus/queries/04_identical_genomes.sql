-- The same genome deposited again and again. sequence_md5 identifies byte-identical sequences,
-- so a GROUP BY on it finds the complete genomes that were sequenced most often without a single
-- difference - and how long that exact genome kept turning up.
SELECT
    any(species) AS species,
    count() AS deposits,
    uniqExact(country) AS countries,
    min(collection_date) AS first_collected,
    max(collection_date) AS last_collected,
    any(length) AS genome_length,
    hex(sequence_md5) AS md5
FROM datasets.ncbi_virus
WHERE completeness = 'complete' AND length > 5000
GROUP BY sequence_md5
ORDER BY deposits DESC
LIMIT 1000;
