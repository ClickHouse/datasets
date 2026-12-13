-- The reviewed human proteins with the most disease associations, read from the DISEASE comment
-- blocks, with how many natural variants and 3D structures each has.
SELECT
    accession,
    gene,
    protein_name,
    arrayCount(t -> t.topic = 'DISEASE', comment_topics) AS diseases,
    arrayCount(f -> f.type = 'VARIANT', features) AS variants,
    arrayCount(x -> x.database = 'PDB', cross_references) AS pdb_structures,
    length(pubmed_ids) AS papers
FROM datasets.uniprot_proteins
WHERE reviewed AND tax_id = 9606
ORDER BY diseases DESC, papers DESC
LIMIT 1000;
