-- The Foreign Contamination Screen: what NCBI found in a submitted assembly that did not come from
-- the organism it was supposed to come from.
--
-- Sequencing picks up whatever else was in the tube - the host of a parasite, a reagent's
-- bacterium, the sequencing adaptors themselves, a lab's other project. FCS-GX aligns every contig
-- against a database spanning the tree of life and reports the division each one actually looks
-- like. The per-division columns at the end are contaminant lengths in bases, so a plant assembly
-- with a large `prok` is a plant assembly with bacteria in it.
--
-- `asserted_division` is what the submitter claimed, `top_inferred_division` what the sequence says.
-- The action counts (exclude/fix/trim/...) are how many contigs FCS recommends each treatment for.
-- Both archives are here, told apart by `source`.
ATTACH TABLE datasets.ncbi_fcs UUID 'b755d6bb-6382-549b-a86c-98b605ceca15'
(
    assembly_accession String,
    source LowCardinality(String),               -- 'genbank' or 'refseq'
    fcs_gx_software_rev LowCardinality(String),
    fcs_gx_db_rev LowCardinality(String),
    fcs_gx_run_date DateTime,
    asserted_division LowCardinality(String),    -- what the submitter said, e.g. prok:a-proteobacteria
    top_inferred_division LowCardinality(String),-- what the sequence looks like
    aggregate_coverage Nullable(Float32),
    total_contaminant_accessions UInt32,
    total_contaminant_length UInt64,             -- bases
    fraction_contaminated Nullable(Float32),
    exclude_ct UInt32,                           -- contigs FCS recommends dropping
    fix_ct UInt32,
    trim_ct UInt32,
    rare_ct UInt32,
    review_ct UInt32,
    info_ct UInt32,
    adaptor_vector_ct UInt32,
    organelle_ct UInt32,
    -- contaminant bases attributed to each division
    primates UInt64,
    anml_minus_primates UInt64,
    fung UInt64,
    plnt UInt64,
    prst UInt64,
    prok UInt64,
    arch UInt64,
    virs UInt64,
    synt UInt64,
    adaptor_vector UInt64,
    retrieved_at DateTime
)
ENGINE = ReplacingMergeTree(retrieved_at)
ORDER BY (source, assembly_accession)
SETTINGS disk = 'datasets', refresh_parts_interval = 3600;
