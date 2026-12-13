-- Who sequenced the pandemic into the open record. SARS-CoV-2 genomes deposited in GenBank by
-- country of collection and year. GISAID holds more, under terms that forbid republishing; this is
-- the open part, and it is lopsided towards a few countries.
SELECT
    country,
    count() AS genomes,
    countIf(collection_year = 2020) AS y2020,
    countIf(collection_year = 2021) AS y2021,
    countIf(collection_year = 2022) AS y2022,
    countIf(collection_year = 2023) AS y2023,
    countIf(collection_year >= 2024) AS since_2024
FROM datasets.ncbi_virus
WHERE species = 'Betacoronavirus pandemicum' AND completeness = 'complete'
GROUP BY country
ORDER BY genomes DESC
LIMIT 1000;
