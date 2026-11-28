-- Which monthly Hathifile hathitrust_volumes was loaded from. Written after the swap: the load
-- replaces the table, so a crash in between costs one repeated download and nothing else.
ATTACH TABLE datasets.hathitrust_snapshots UUID 'f7cd5537-da47-5099-8543-e9526e9f0590'
(
    file String COMMENT 'hathi_full_<YYYYMMDD>.txt.gz',
    file_date Date COMMENT 'The date in the name; HathiTrust publishes the full file on the first of the month',
    compressed_bytes UInt64,
    volumes UInt64 COMMENT 'Rows loaded',
    loaded_at DateTime
)
ENGINE = ReplacingMergeTree(loaded_at)
ORDER BY file
SETTINGS disk = 'datasets', refresh_parts_interval = 86400;
