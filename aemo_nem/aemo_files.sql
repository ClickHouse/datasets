-- Which files of AEMO's monthly archive are loaded, and how many rows each held. A row lands here only
-- after the file's rows are in its table and their number matches the trailer AEMO puts in every file.
-- A file AEMO issues again with another size is loaded again.
ATTACH TABLE datasets.aemo_files UUID '4d86d516-695a-5e3a-9550-493de1bde705'
(
    `table`         LowCardinality(String) COMMENT 'Table of this dataset the file belongs to',
    `archive_month` Date                   COMMENT 'Month of the archive',
    `folder`        LowCardinality(String) COMMENT 'Folder of the archive: DATA or PREDISP_ALL_DATA',
    `file`          String                 COMMENT 'Name of the file',
    `bytes`         UInt64                 COMMENT 'Size of the zip file',
    `rows`          UInt64                 COMMENT 'Rows in the file',
    `loaded_at`     DateTime DEFAULT now() COMMENT 'When it was loaded'
)
ENGINE = ReplacingMergeTree(loaded_at)
ORDER BY (table, archive_month, folder, file)
SETTINGS disk = 'datasets', refresh_parts_interval = 21600;
