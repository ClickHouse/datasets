-- The ledger: one row per GenBank release file loaded. A file is pending until it has a row for
-- the current release. `records` and `bases` come from the file's own header line ("18908 loci,
-- 657371328 bases"), read separately from the parse, and the loader checks the rows it inserted
-- against them before recording the file.
ATTACH TABLE datasets.genbank_files UUID 'b504b0eb-b8d7-52e9-aeb1-aff20fd6228c'
(
    release String COMMENT 'GenBank release, e.g. 274.0',
    file String COMMENT 'e.g. gbbct1.seq.gz',
    division LowCardinality(String),
    records UInt64,
    bases UInt64,
    loaded_at DateTime
)
ENGINE = ReplacingMergeTree(loaded_at)
ORDER BY (release, file)
SETTINGS disk = 'datasets', refresh_parts_interval = 86400;
