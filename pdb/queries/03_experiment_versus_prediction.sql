-- How much of known protein space has an experimental structure, and how much only a predicted
-- one? Human Swiss-Prot proteins whose exact sequence (or the chain of it) is in the PDB, against
-- those with only an AlphaFold model. Joins UniProt, PDB and AlphaFold.
SELECT
    countIf(p.sequence_md5 IN (SELECT sequence_md5 FROM datasets.pdb_chains)) AS exact_in_pdb,
    countIf(has(arrayMap(x -> x.database, p.cross_references), 'PDB')) AS any_pdb_structure,
    countIf(p.accession IN (SELECT uniprot_accession FROM datasets.alphafold_models WHERE provider = 'GDM')) AS alphafold_model,
    count() AS human_reviewed_proteins
FROM datasets.uniprot_proteins AS p
WHERE p.reviewed AND p.tax_id = 9606;
