-- Other names of every STRING protein: gene symbols, UniProt and Ensembl ids, RefSeq, synonyms -
-- the way into STRING from any other dataset. From protein.aliases.v12.0.txt.gz.
ATTACH TABLE datasets.string_aliases UUID 'ce8c64cd-df37-588a-8237-0a0befa1acec'
(
    tax_id UInt32,
    protein_id String,
    alias String,
    source LowCardinality(String) COMMENT 'Where the alias comes from, e.g. UniProt_AC, Ensembl_gene, BLAST_KEGG_NAME'
)
ENGINE = MergeTree
ORDER BY (tax_id, protein_id, alias)
SETTINGS disk = 'datasets', refresh_parts_interval = 2592000;
