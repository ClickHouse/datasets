-- Which quarterly index files sec_edgar_filings was built from, and when.
--
-- One row per quarter per build. A build replaces the whole table, so the newest build's rows sum
-- to the table's count. Written after the swap: a crash between the two costs a repeated build,
-- never a double count.
--
-- SEC EDGAR, public domain (work of the US government).
ATTACH TABLE datasets.sec_edgar_index_files UUID '31ea9a05-7bc5-5684-b081-a599bc048e98'
(
    quarter LowCardinality(String) COMMENT '1993Q1 ... the quarter in progress',
    etag String COMMENT 'The ETag of master.gz when it was read: the MD5 of the file',
    bytes UInt64 COMMENT 'Size of master.gz',
    rows UInt64 COMMENT 'Filing lines in the file, counted separately from the insert',
    loaded_at DateTime COMMENT 'The build; every quarter of one build shares it'
)
ENGINE = MergeTree
ORDER BY (loaded_at, quarter)
SETTINGS disk = 'datasets', refresh_parts_interval = 3600;
