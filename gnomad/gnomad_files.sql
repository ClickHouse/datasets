-- The ledger: one row per gnomAD VCF loaded (one chromosome of one dataset). A file is pending
-- until it has a row here. Each file is loaded into a staging table of its own and moved in whole,
-- so a row here means the whole file is in the table, and `records` - counted by the parser from
-- the file itself - is what the monitor reconciles against the table.
ATTACH TABLE datasets.gnomad_files UUID '4c5902f1-3ca8-50d3-b7d8-0492f5459189'
(
    dataset LowCardinality(String) COMMENT 'genomes, exomes or joint',
    release LowCardinality(String) COMMENT 'gnomAD release the file belongs to, e.g. 4.1.1',
    file String COMMENT 'Object key under s3://gnomad-public-us-east-1/',
    chrom LowCardinality(String),
    bytes UInt64 COMMENT 'Compressed size of the VCF',
    records UInt64 COMMENT 'Data lines in the VCF, counted by vcf2tsv',
    loaded_at DateTime
)
ENGINE = ReplacingMergeTree(loaded_at)
ORDER BY (dataset, file)
SETTINGS disk = 'datasets', refresh_parts_interval = 86400;
