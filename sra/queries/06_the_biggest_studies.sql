-- The largest studies in the archive by volume of data, with what they sequenced and on what.
SELECT
    sra_study,
    bioproject,
    any(center_name) AS center,
    any(organism) AS organism,
    count() AS runs,
    formatReadableQuantity(sum(mbases) * 1e6) AS bases,
    topK(2)(instrument) AS instruments,
    min(releasedate) AS first_release
FROM datasets.sra_runs
GROUP BY sra_study, bioproject
ORDER BY sum(mbases) DESC
LIMIT 1000;
