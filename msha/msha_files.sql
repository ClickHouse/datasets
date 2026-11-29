-- The load ledger: one row per data set per weekly file MSHA published and we loaded.
--
-- MSHA replaces every zip whole each Friday ("All updates are complete replacements of each of
-- the files"), so a table is always exactly one file, and the row for it says which: the zip's
-- SHA-256 and Last-Modified, how many data lines it had, how many of those were malformed (wrong
-- number of fields after parsing - refused above a handful, see msha/lib.sh), how many lines were
-- not UTF-8 and were read as Windows-1252, and how many rows went in. The monitor holds each
-- table's count to the latest rows_loaded here.
--
-- An update skips a data set whose zip has the same SHA-256 as the last one loaded, so a week in
-- which MSHA did not publish (it happens - "Due to technical issues the data for this week will be
-- postponed") costs one download and no writes.
ATTACH TABLE datasets.msha_files UUID '84e6973b-06b0-590a-b222-f5d2a3890b2e'
(
    table_name LowCardinality(String) COMMENT 'The msha_ table, without the prefix: mines, violations, ...',
    zip_name LowCardinality(String) COMMENT 'The file on arlweb.msha.gov/OpenGovernmentData/DataSets/',
    zip_sha256 String COMMENT 'SHA-256 of the downloaded zip; an unchanged hash is not reloaded',
    zip_bytes UInt64,
    zip_last_modified Nullable(DateTime('UTC')) COMMENT 'The server''s Last-Modified for the zip: in practice the Friday MSHA regenerated it',
    member_name String COMMENT 'The one file inside the zip, e.g. Violations.txt',
    member_bytes UInt64,
    lines UInt64 COMMENT 'Data lines in the file, header and preamble excluded',
    malformed UInt64 COMMENT 'Data lines that did not parse into the header''s number of fields and were not loaded',
    cp1252_lines UInt64 COMMENT 'Data lines that were not valid UTF-8 and were decoded as Windows-1252',
    rows_loaded UInt64 COMMENT 'Rows the insert wrote (from query_log): lines - malformed, or the load is refused',
    loaded_at DateTime('UTC') DEFAULT now()
)
ENGINE = ReplacingMergeTree(loaded_at)
ORDER BY (table_name, zip_sha256)
SETTINGS disk = 'datasets', refresh_parts_interval = 21600;
