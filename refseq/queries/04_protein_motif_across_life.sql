-- A protein motif across the tree of life: the C2H2 zinc finger, C-x(2,4)-C-x(12)-H-x(3,5)-H, the
-- most common DNA-binding domain in animals. In how many curated proteins of each kingdom does it
-- occur, and how many copies per protein? A regular-expression scan over curated (NP_) proteins.
SELECT
    lineage[2] AS kingdom,
    count() AS curated_proteins,
    countIf(match(sequence, 'C.{2,4}C.{12}H.{3,5}H')) AS with_zinc_finger,
    round(with_zinc_finger / curated_proteins * 100, 2) AS pct,
    max(length(extractAll(sequence, 'C.{2,4}C.{12}H.{3,5}H'))) AS most_fingers_in_one
FROM datasets.refseq_protein
WHERE startsWith(accession, 'NP_') AND lineage[1] = 'Eukaryota'
GROUP BY kingdom
ORDER BY curated_proteins DESC
LIMIT 1000;
