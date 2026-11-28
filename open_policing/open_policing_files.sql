-- The ledger of open_policing_stops: one row per location loaded, with the file it came from and
-- the columns that file carried.
--
-- Coverage is the first thing to check before comparing two locations, and `columns` is where to
-- check it: a standardised column missing from a location's file is NULL for all its stops.
--
--     SELECT location_id, source_rows FROM datasets.open_policing_files
--     WHERE has(columns, 'search_conducted') AND has(columns, 'subject_race') ORDER BY source_rows DESC
--
-- `source_rows` is counted from the file with a CSV parser independent of the load (Python's csv
-- module), and a location is moved into the stops table only if its staged count matches it.
-- Written after the move; a run that died in between finds the rows on its next start and records
-- them rather than loading them again.
--
-- Stanford Open Policing Project, ODC-BY 1.0.
ATTACH TABLE datasets.open_policing_files UUID '16a1aa70-a2f8-5cab-ac4a-5feebf0e24c7'
(
    location_id LowCardinality(String),
    druid LowCardinality(String) COMMENT 'Stanford Digital Repository item: yg821jf8611 (2020) or wb225bk3255 (2023 update)',
    release Date,
    url String,
    bytes UInt64 COMMENT 'Size of the zip',
    md5 String COMMENT 'As the repository states it; the download is checked against it',
    columns Array(String) COMMENT 'The header of the file, in order',
    source_rows UInt64 COMMENT 'Stops in the file, counted independently of the load',
    loaded_at DateTime
)
ENGINE = MergeTree
ORDER BY location_id
SETTINGS disk = 'datasets', refresh_parts_interval = 43200;
