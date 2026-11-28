-- Which registry files each daily build loaded, and how many records each held.
--
-- One row per file per build. `records` is the number of data lines in the FAA's file, `skipped`
-- how many of them failed the fixed-width layout check, and `rows` what was loaded; the newest
-- build's `rows` equal each table's count, which is what the monitor holds the tables to.
-- Written after the tables are swapped, so a crash in between costs a repeated build, never a
-- double count.
ATTACH TABLE datasets.faa_registry_builds UUID '6d1f462b-afac-5787-9f61-79a61dfa48de'
(
    loaded_at DateTime COMMENT 'The build; every file of one build shares it',
    file_date Date COMMENT 'When the FAA generated the files (the date of MASTER.txt in the zip)',
    file LowCardinality(String) COMMENT 'MASTER, DEREG, ACFTREF, ENGINE, DEALER, DOCINDEX or RESERVED',
    `table` LowCardinality(String),
    records UInt64,
    skipped UInt64,
    rows UInt64
)
ENGINE = MergeTree
ORDER BY (loaded_at, file)
SETTINGS disk = 'datasets', refresh_parts_interval = 3600;
