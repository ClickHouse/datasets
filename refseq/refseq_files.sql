-- The ledger: one row per RefSeq release flat file loaded. A file is pending until it has a row for
-- the current release; `records` is the parser's count, checked against the rows inserted.
ATTACH TABLE datasets.refseq_files UUID 'c00e176d-d9cb-533f-bf4f-44dfeaaa2653'
(
    release UInt16 COMMENT 'RefSeq release, e.g. 238',
    file String COMMENT 'e.g. complete.1.genomic.gbff.gz',
    table_name LowCardinality(String),
    records UInt64,
    loaded_at DateTime
)
ENGINE = ReplacingMergeTree(loaded_at)
ORDER BY (release, file)
SETTINGS disk = 'datasets', refresh_parts_interval = 86400;
