-- MBTA GTFS schedule archive: the ledger of LAMP archive files loaded, one row per GTFS file per archive year, with the ETag and row count it was loaded at.
ATTACH TABLE datasets.mbta_gtfs_files UUID '5bd976d1-0269-5f02-a889-0e4bf66f10a1'
(
    file LowCardinality(String) COMMENT 'GTFS file name without .txt, e.g. stop_times; the table is mbta_gtfs_<file>',
    archive_year UInt16,
    url String,
    etag String,
    last_modified DateTime,
    size UInt64 COMMENT 'Bytes of the parquet file',
    rows UInt64 COMMENT 'Rows loaded from it, equal to the rows the parquet file declares',
    loaded_at DateTime DEFAULT now()
)
ENGINE = ReplacingMergeTree(loaded_at)
ORDER BY (file, archive_year)
SETTINGS disk = 'datasets', refresh_parts_interval = 3600;
