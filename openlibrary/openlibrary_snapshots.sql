-- Which monthly dump each Open Library table was last loaded from.
--
-- One row per (dump, file), written after that file's table has been swapped in. A run skips
-- what is here, so a run that dies part-way through a month resumes at the first table not yet
-- replaced; a crash between the swap and this row costs one repeated download, never a double
-- count, because every load replaces its table rather than appending to it.
ATTACH TABLE datasets.openlibrary_snapshots UUID '7bf0c7f8-37a2-554f-8adc-af0dd5ad3a91'
(
    dump Date COMMENT 'The date in the dump''s name, ol_dump_<date>',
    file LowCardinality(String) COMMENT 'The kind: editions, works, authors, ratings, reading-log, ...',
    compressed_bytes UInt64,
    rows UInt64 COMMENT 'Rows loaded from it',
    loaded_at DateTime
)
ENGINE = ReplacingMergeTree(loaded_at)
ORDER BY (dump, file)
SETTINGS disk = 'datasets', refresh_parts_interval = 86400;
