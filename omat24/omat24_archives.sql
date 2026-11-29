-- One row per release tarball of OMat24 that has been loaded completely: what it was, how big it
-- was when it was read, and how many files and rows came out of it.
--
-- This is a record, not the ledger. What is already loaded is decided from omat24 itself (the
-- distinct source_file values of a tarball's split and subset), so a run that dies between its
-- last insert and this row loses nothing and duplicates nothing - the next run finds every file
-- present and only writes this row. The monitor compares each row's `rows` against the table, and
-- the update compares `content_length` and `last_modified` against the server's, to notice a
-- re-release.
ATTACH TABLE datasets.omat24_archives UUID '0f5acd61-7077-5f2e-a5fb-740d5c2fe311'
(
    split LowCardinality(String),
    subset LowCardinality(String),
    url String COMMENT 'The tarball on dl.fbaipublicfiles.com',
    content_length UInt64 COMMENT 'Its size in bytes when it was loaded',
    last_modified String COMMENT 'Its Last-Modified header when it was loaded',
    files UInt32 COMMENT '.aselmdb files in the tarball',
    rows UInt64 COMMENT 'Rows loaded from it',
    loaded_at DateTime('UTC')
)
ENGINE = ReplacingMergeTree(loaded_at)
ORDER BY (split, subset)
SETTINGS disk = 'datasets', refresh_parts_interval = 86400;
