-- Proteins nobody understands that AlphaFold folds with confidence: reviewed (Swiss-Prot)
-- entries named "uncharacterized" with a very-high-confidence model - well-defined structures
-- awaiting a function. Joins AlphaFold to UniProt on the accession.
SELECT
    p.accession,
    p.entry_name,
    p.organism,
    p.length,
    round(a.mean_plddt, 1) AS plddt,
    concat('https://alphafold.ebi.ac.uk/entry/', p.accession) AS link
FROM datasets.uniprot_proteins AS p
INNER JOIN datasets.alphafold_models AS a ON a.uniprot_accession = p.accession
WHERE p.reviewed AND p.protein_name LIKE 'Uncharacterized protein%'
  AND a.provider = 'GDM' AND a.mean_plddt > 90 AND p.length > 150
ORDER BY a.mean_plddt DESC
LIMIT 1000;
