-- Which UCDP files every build of the ucdp tables was made from, and how many rows each holds.
--
-- A build rebuilds every table from the files listed on ucdp.uu.se/downloads/ when that list
-- changes - a new candidate month, a new yearly release. `source_rows` is counted from the file
-- with a CSV parser independent of the load (Python's csv module), and the build stops unless
-- each staged table holds exactly that many rows. The newest build's rows therefore sum, per
-- table, to the table's count, which the monitor checks.
--
-- Written after the swap. A build replaces the tables rather than appending to them, so a crash
-- between the two costs one repeated build, never a double count.
ATTACH TABLE datasets.ucdp_files UUID '5e48dfe8-17d9-5577-a74d-67e9572f3044'
(
    build DateTime COMMENT 'When the build ran; every file of one build shares it',
    table_name LowCardinality(String),
    url String,
    bytes UInt64 COMMENT 'Size of the downloaded file (the zip, for the yearly datasets)',
    source_rows UInt64 COMMENT 'Data rows in the file, counted independently of the load',
    release String COMMENT 'UCDP version: 26.1 for a yearly file, 26.0.10 or 26.01.26.09 for a candidate release'
)
ENGINE = MergeTree
ORDER BY (build, table_name, url)
SETTINGS disk = 'datasets', refresh_parts_interval = 21600;
