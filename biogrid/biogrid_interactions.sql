-- Every interaction in BioGRID: protein-protein and genetic interactions curated from the
-- literature, across all organisms, one row per reported interaction (an interaction reported by
-- two papers, or found by two methods, is two rows). From BIOGRID-ALL-<version>.tab3.
ATTACH TABLE datasets.biogrid_interactions UUID '6e240a65-adde-51a4-b8f1-fd6a46314000'
(
    interaction_id UInt64 COMMENT 'BioGRID interaction id',
    entrez_a Nullable(UInt64), entrez_b Nullable(UInt64),
    biogrid_id_a UInt64, biogrid_id_b UInt64,
    systematic_name_a String, systematic_name_b String,
    symbol_a String COMMENT 'Official gene symbol of interactor A',
    symbol_b String,
    synonyms_a Array(String), synonyms_b Array(String),
    experimental_system LowCardinality(String) COMMENT 'Two-hybrid, Affinity Capture-MS, Synthetic Lethality, Reconstituted Complex, ...',
    experimental_system_type LowCardinality(String) COMMENT 'physical or genetic',
    author String COMMENT 'First author and year of the publication',
    publication String COMMENT 'PUBMED:<id> or DOI:<doi>',
    pubmed_id Nullable(UInt32),
    tax_id_a UInt32, tax_id_b UInt32,
    organism_a LowCardinality(String), organism_b LowCardinality(String),
    throughput LowCardinality(String) COMMENT 'Low Throughput, High Throughput, or both',
    score Nullable(Float64) COMMENT 'Score reported by high-throughput studies, where they give one',
    modification LowCardinality(String) COMMENT 'For biochemical activity interactions: Phosphorylation, Ubiquitination, ...',
    qualifications String,
    tags Array(String),
    source_database LowCardinality(String),
    swissprot_a Array(String), trembl_a Array(String), refseq_a Array(String),
    swissprot_b Array(String), trembl_b Array(String), refseq_b Array(String),
    ontology_term_ids Array(String), ontology_term_names Array(String), ontology_term_categories Array(String),
    ontology_qualifier_ids Array(String), ontology_qualifier_names Array(String), ontology_term_types Array(String)
)
ENGINE = MergeTree
ORDER BY (tax_id_a, symbol_a, symbol_b, interaction_id)
SETTINGS disk = 'datasets', refresh_parts_interval = 86400;
