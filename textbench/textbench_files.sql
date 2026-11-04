-- One row per Parquet part imported, which is how a two-terabyte load resumes.
--
-- The source is 50 files of a billion rows each, about 41 GB apiece. Each is imported in one
-- statement and recorded here when it lands, so an interrupted run restarts at the file it
-- reached rather than at the beginning.
--
--     SELECT count() AS parts, sum(rows) AS rows, formatReadableSize(sum(bytes)) AS parquet
--     FROM datasets.textbench_files FINAL
ATTACH TABLE datasets.textbench_files UUID '6bb571df-a59b-5a26-8941-be15636ac4fa'
(
    part LowCardinality(String) COMMENT 'e.g. part_000.parquet',
    rows UInt64,
    bytes UInt64 COMMENT 'The Parquet file as it is served',
    first_time DateTime64(3, 'UTC'),
    last_time DateTime64(3, 'UTC'),
    loaded_at DateTime
)
ENGINE = ReplacingMergeTree(loaded_at)
ORDER BY part
SETTINGS disk = 'datasets', refresh_parts_interval = 43200;
