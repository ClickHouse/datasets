-- Where the structures were published: the journals that feed COD, and the years they cover.
SELECT
    journal,
    count() AS structures,
    min(year) AS first,
    max(year) AS last,
    round(100 * countIf(doi != '') / count()) AS with_doi_pct,
    round(100 * countIf(fobs_code IS NOT NULL) / count()) AS with_structure_factors_pct
FROM datasets.cod_structures
WHERE journal != ''
GROUP BY journal
ORDER BY structures DESC
LIMIT 1000;
