-- The ledger: one row per chromosome VCF loaded, with the record count the parser took from it.
ATTACH TABLE datasets.thousand_genomes_files UUID '75893bee-3245-51ce-bd05-893c90425cb5'
(
    file String,
    chrom LowCardinality(String),
    records UInt64,
    loaded_at DateTime
)
ENGINE = ReplacingMergeTree(loaded_at)
ORDER BY file
SETTINGS disk = 'datasets', refresh_parts_interval = 2592000;
