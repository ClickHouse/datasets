-- Which MDSConnect file each loc_marc table was built from, and how many records it held.
--
-- Written after the table's swap, one row per file. The source is a frozen snapshot, so a table
-- with a row here for every file in its set is done and a re-run skips it; one without is
-- rebuilt whole through a staging table, so a crash between swap and ledger costs a repeated
-- download and nothing else.
ATTACH TABLE datasets.loc_marc_files UUID 'f1b1a3f2-4d23-5eb8-bef8-b9e2e597240a'
(
    file String COMMENT 'BooksAll.2016.part01.utf8.gz',
    collection LowCardinality(String),
    target LowCardinality(String) COMMENT 'The table it was loaded into',
    compressed_bytes UInt64,
    records UInt64 COMMENT 'Records parsed from it',
    malformed UInt64 COMMENT 'Records skipped because their directory did not match their data',
    loaded_at DateTime
)
ENGINE = ReplacingMergeTree(loaded_at)
ORDER BY file
SETTINGS disk = 'datasets', refresh_parts_interval = 86400;
