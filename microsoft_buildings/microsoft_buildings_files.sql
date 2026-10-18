-- The load ledger: one row per quadkey file, which is one unit of work.
--
-- Microsoft publishes the footprints as 30,344 gzipped files, one per (region, quadkey), listed
-- in a `dataset-links.csv` index. A file is between a few kilobytes and a few hundred megabytes,
-- and the whole set is about 117 GB compressed, so the load has to be resumable at file
-- granularity and this is what makes it so.
--
-- `source_rows` is the line count of the decompressed file and `rows_loaded` is what query_log
-- says arrived. They must be equal: a file that loaded nine tenths of its buildings would leave
-- a hole in the map that no query would report as an error.
--
-- `release` is the dated directory the index pointed at. Microsoft reissues the whole collection
-- rather than patching it, so mixing two releases would mean two different vintages of the same
-- city on top of each other.
ATTACH TABLE datasets.microsoft_buildings_files UUID '140d2068-ea8c-5074-8890-f817f76e5863'
(
    country LowCardinality(String),
    quadkey String,
    release LowCardinality(String),             -- the dated directory, e.g. '2026-02-03'
    url String,
    bytes UInt64,                               -- the compressed file as fetched
    source_rows UInt64,                         -- lines in the decompressed GeoJSONL
    rows_loaded UInt64,                         -- what query_log says the insert wrote
    multi_ring UInt32,                          -- features with holes; see microsoft_buildings.sql
    loaded_at DateTime
)
ENGINE = ReplacingMergeTree(loaded_at)
-- No PARTITION BY. 30,000 rows.
ORDER BY (country, quadkey)
SETTINGS disk = 'datasets', refresh_parts_interval = 86400;
