-- The BioSample attributes are free-form key/value pairs, kept whole in a Map. Here: the hosts
-- recorded for gut metagenome runs - attributes['host_sam'] - which shows how far beyond humans
-- and mice microbiome sequencing has gone.
SELECT
    lower(attributes['host_sam']) AS host,
    count() AS runs,
    uniqExact(sra_study) AS studies
FROM datasets.sra_runs
WHERE organism = 'gut metagenome' AND host != ''
GROUP BY host
ORDER BY runs DESC
LIMIT 1000;
