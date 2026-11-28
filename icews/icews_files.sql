-- Which Dataverse files icews_events and polecat_events were built from, and how many rows each
-- held: one row per file per build.
--
-- `source_rows` is counted from the file by Python, independently of the load, and
-- `duplicate_rows` is how many of them repeat an earlier row of the same file exactly (2021 and
-- 2022 of ICEWS do); the table holds source_rows - duplicate_rows for each file, and a build that
-- staged anything else was refused. `version` is the Dataverse version of the record, which the
-- monthly update compares to decide whether to rebuild.
--
-- Written after the swap. A build replaces its table rather than appending to it, so a crash
-- between the two costs one repeated build, never a double count.
ATTACH TABLE datasets.icews_files UUID '862de539-df65-5a37-a074-724f247b5d88'
(
    table_name LowCardinality(String) COMMENT 'icews_events or polecat_events',
    version String COMMENT 'Dataverse version of the record, e.g. 37.0',
    file_id UInt64 COMMENT 'Dataverse file id',
    file_name String,
    member String COMMENT 'The .tab inside the zip, or the file itself',
    bytes UInt64,
    md5 String,
    source_rows UInt64,
    duplicate_rows UInt64,
    loaded_at DateTime
)
ENGINE = MergeTree
ORDER BY (table_name, loaded_at, file_name)
SETTINGS disk = 'datasets', refresh_parts_interval = 86400;
