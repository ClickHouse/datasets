-- RNAcentral's cross-references: every record in an expert database (ENA, Ensembl, miRBase, Rfam,
-- GtRNAdb, SILVA, LncBook, PDBe, ...) that has a given sequence, with its species and RNA type.
-- One row per (sequence, database record). From id_mapping.tsv.
ATTACH TABLE datasets.rnacentral_xrefs UUID '439cb822-7531-503f-8f87-3f24259e562f'
(
    urs String,
    database LowCardinality(String) COMMENT 'Expert database, e.g. ENA, MIRBASE, GTRNADB, RFAM',
    external_id String COMMENT 'The record''s id in that database',
    tax_id UInt32 COMMENT 'NCBI taxonomy id of the organism',
    rna_type LowCardinality(String) COMMENT 'Sequence Ontology type: rRNA, tRNA, pre_miRNA, lncRNA, ...',
    gene String COMMENT 'Gene name, where the database gives one'
)
ENGINE = MergeTree
ORDER BY (urs, database)
SETTINGS disk = 'datasets', refresh_parts_interval = 86400;
