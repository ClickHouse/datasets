-- Domain architectures: the ordered sequence of Pfam domains along each reviewed human protein, and
-- the most common architectures - kinase domains alone, zinc-finger arrays, immunoglobulin repeats.
SELECT
    architecture,
    count() AS proteins,
    groupArray(5)(protein_short_name) AS examples
FROM
(
    SELECT
        protein_accession,
        any(protein_short_name) AS protein_short_name,
        arrayStringConcat(arrayMap(x -> x.2, arraySort(x -> x.1, groupArray((location_start, match_short_name)))), ' - ') AS architecture
    FROM datasets.interpro_matches
    WHERE match_database = 'PFAM' AND reviewed AND tax_id = 9606
    GROUP BY protein_accession
)
GROUP BY architecture
ORDER BY proteins DESC
LIMIT 1000;
