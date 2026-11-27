-- One protein across the databases: human p53's UniProt entry, its UniRef clusters, its
-- AlphaFold model confidence, and its pathogenic ClinVar variants - four datasets on one accession.
SELECT
    p.accession,
    p.gene,
    p.length,
    m.uniref50,
    (SELECT members FROM datasets.uniref_clusters WHERE identity = 50 AND cluster_id = m.uniref50) AS uniref50_members,
    (SELECT mean_plddt FROM datasets.alphafold_models WHERE provider = 'GDM' AND model_id = 'AF-P04637-F1') AS alphafold_plddt,
    (SELECT count() FROM datasets.clinvar_variants
      WHERE assembly = 'GRCh38' AND gene_symbol = 'TP53' AND clinical_significance LIKE 'Pathogenic%') AS pathogenic_variants
FROM datasets.uniprot_proteins AS p
INNER JOIN datasets.uniprot_idmapping AS m ON m.accession = p.accession
WHERE p.accession = 'P04637';
