-- Which dbSNP VCFs are loaded: one row per (assembly, build). The table holds the newest build of
-- each assembly; `records` is the parser's count of the file's data lines.
ATTACH TABLE datasets.dbsnp_files UUID 'c765bb0d-a106-550a-8bb0-3e7b2d4294c9'
(
    assembly LowCardinality(String),
    build UInt16 COMMENT 'dbSNP build, e.g. 157',
    file String,
    bytes UInt64,
    records UInt64,
    loaded_at DateTime
)
ENGINE = ReplacingMergeTree(loaded_at)
ORDER BY (assembly, build)
SETTINGS disk = 'datasets', refresh_parts_interval = 86400;
