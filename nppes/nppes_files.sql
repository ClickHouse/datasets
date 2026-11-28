-- Which CMS files each build read, and how many rows each held and contributed.
--
-- One row per table per source file per build. `source_rows` is the file's own count, read
-- straight from the CSV; `loaded_rows` how many of its rows survived into the table (a weekly
-- file's rows replace the monthly file's for the same NPI, so the monthly file loses a few);
-- `table_rows` the table's count after the build, which the monitor holds the table to.
-- Written after the swaps, so a crash in between repeats a build rather than doubling one.
ATTACH TABLE datasets.nppes_files UUID 'b3a9f496-8aad-5f55-898e-37c12157ee37'
(
    loaded_at DateTime COMMENT 'The build',
    files String COMMENT 'Every zip the build read, space-separated: the monthly bundle and the weeklies after it',
    `table` LowCardinality(String),
    file String COMMENT 'The CSV inside the zip, e.g. npidata_pfile_20050523-20261102.csv',
    source_rows UInt64,
    loaded_rows UInt64,
    table_rows UInt64
)
ENGINE = MergeTree
ORDER BY (loaded_at, `table`, file)
SETTINGS disk = 'datasets', refresh_parts_interval = 3600;
