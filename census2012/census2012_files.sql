-- Which of the census's 244,428 source files are in these tables, and what each one held. The census
-- ships a manifest with a sha1 and both sizes for every file; a row lands here once that file's
-- records have been inserted, so this table is both the loader's memory and the honest answer to
-- "is this complete yet".
ATTACH TABLE datasets.census2012_files UUID 'c7c604fe-0978-509f-8ffb-3228cbdc1ebb'
(
    path String,                             -- as in the census manifest, e.g. '/rdns/156.zpaq'
    component LowCardinality(String),        -- 'rdns', 'icmp_ping', 'serviceprobes', ...
    sha1 String,                             -- the manifest's checksum of the compressed file
    compressed_bytes UInt64,
    raw_bytes UInt64,                        -- what it decompresses to, per the manifest
    rows UInt64,                             -- what we actually inserted from it
    loaded_at DateTime
)
-- Replacing, because reloading a file after a failed attempt should leave one row, not two.
ENGINE = ReplacingMergeTree(loaded_at)
ORDER BY path
SETTINGS disk = 'datasets', min_bytes_for_wide_part = '1Gi';
