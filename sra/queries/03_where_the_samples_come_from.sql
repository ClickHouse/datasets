-- Where the samples were collected, by the country NCBI resolved from each BioSample, and how
-- much of each country's sequencing is human, environmental (metagenomes), or other organisms.
SELECT
    geo_loc_name_country_calc AS country,
    count() AS runs,
    round(countIf(organism = 'Homo sapiens') / runs * 100, 1) AS human_pct,
    round(countIf(organism LIKE '%metagenome%') / runs * 100, 1) AS metagenome_pct,
    uniqExact(organism) AS organisms
FROM datasets.sra_runs
WHERE country NOT IN ('', 'uncalculated')
GROUP BY country
ORDER BY runs DESC
LIMIT 1000;
