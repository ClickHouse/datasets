-- The experiments: one row per PubChem assay, with what it measured and against what.
--
--     -- Every assay against a human kinase, biggest first.
--     SELECT aid, name, tested_sids, active_sids FROM datasets.pubchem_assays
--     WHERE has(gene_ids, 1956) ORDER BY tested_sids DESC
--
-- `target_accessions`, `uniprot_ids` and `gene_ids` are what make this dataset join to the rest
-- of biology - an assay's target is a protein accession, which is a row of UniProt, which is a
-- gene, which is a row of NCBI Gene. They are arrays because an assay can have several targets
-- and most have none at all: a cytotoxicity screen is measured against a cell line, not a
-- protein.
--
-- The counts are the source's own and are the quick way to find the screens worth looking at:
-- a confirmatory assay on forty compounds and a primary screen on four hundred thousand are
-- both rows here.
ATTACH TABLE datasets.pubchem_assays UUID 'c70c7ede-b97a-5793-829b-0b6ca3fdadfc'
(
    aid UInt32,                                 -- joins pubchem_bioactivity
    name String,
    source_name LowCardinality(String),         -- the depositing centre
    source_id String,
    substance_type LowCardinality(String),      -- 'small-molecule', 'nucleotide', ...
    -- 'Screening' for a primary HTS, 'Confirmatory' for a dose-response follow-up, 'Summary'
    -- for a roll-up of several. A summary assay's rows duplicate its children's.
    outcome_type LowCardinality(String),
    project_category LowCardinality(String),
    assay_group String,
    assay_types String,
    target_accessions Array(String),            -- protein accessions; joins uniprot when we have it
    uniprot_ids Array(String),
    gene_ids Array(UInt32),
    target_taxids Array(UInt32),
    taxonomy_ids Array(UInt32),
    cell_ids Array(UInt32),
    tested_sids UInt32,
    active_sids UInt32,
    tested_cids UInt32,
    active_cids UInt32,
    deposited Date,
    modified Date,

    -- Full-text search over `name`, case-insensitively. The `preprocessor` folds each
    -- token as it is stored and folds the search term the same way at query time, so the column
    -- itself is untouched and `hasToken(name, 'Word')` matches whatever case the text used.
    --
    -- Only `hasToken`, `hasAllTokens` and `hasAnyTokens` read this index. `LIKE`, `ILIKE`,
    -- `position()`, `match()` and `multiSearchAny()` all scan the column whole - measured, not
    -- assumed. For a phrase, narrow with `hasAllTokens` and recheck adjacency with `position`.
    -- See "Full-text search" in the top-level README.
    INDEX name_text(name) TYPE text(tokenizer = 'splitByNonAlpha', preprocessor = lowerUTF8(name)) GRANULARITY 1
)
ENGINE = MergeTree
ORDER BY aid
SETTINGS disk = 'datasets', refresh_parts_interval = 21600;
