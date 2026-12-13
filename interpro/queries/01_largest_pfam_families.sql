-- The largest Pfam families by the number of proteins they occur in, and how widely across life.
SELECT
    match_accession,
    any(match_short_name) AS family,
    uniqExact(protein_accession) AS proteins,
    uniqExact(tax_id) AS organisms,
    any(interpro_accession) AS interpro
FROM datasets.interpro_matches
WHERE match_database = 'PFAM'
GROUP BY match_accession
ORDER BY proteins DESC
LIMIT 1000;
