-- UniProt's own mapping of every UniProtKB entry to the identifiers of other resources, from
-- idmapping_selected.tab.
--
-- Most of these also appear in uniprot_proteins.cross_references; what only this table has is the
-- entry's UniRef cluster at each identity level and its UniParc id - the links into uniref_clusters
-- and UniParc - and NCBI GI numbers.
ATTACH TABLE datasets.uniprot_idmapping UUID '0a0c2bc8-f44a-5e33-a7c6-31d3bbad4c3c'
(
    accession String,
    entry_name String,
    gene_ids Array(String) COMMENT 'NCBI Gene (Entrez) ids',
    refseq Array(String),
    gi Array(String),
    pdb Array(String),
    go Array(String),
    uniref100 String COMMENT 'e.g. UniRef100_P04637',
    uniref90 String,
    uniref50 String,
    uniparc String COMMENT 'UniParc id, UPI...',
    pir Array(String),
    tax_id UInt32,
    mim Array(String) COMMENT 'OMIM ids',
    unigene Array(String),
    pubmed_ids Array(UInt32),
    embl Array(String),
    embl_cds Array(String),
    ensembl Array(String),
    ensembl_trs Array(String),
    ensembl_pro Array(String),
    additional_pubmed_ids Array(UInt32)
)
ENGINE = MergeTree
ORDER BY accession
SETTINGS disk = 'datasets', refresh_parts_interval = 86400;
