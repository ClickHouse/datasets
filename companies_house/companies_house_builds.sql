-- Which Companies House snapshot each table was last built from, with the source's own counts.
--
-- One row per table per build. For the PSC tables `source_rows` is the count the snapshot states
-- in its own closing totals record; for the company table it is the number of rows in the CSV.
-- `rows` is what was loaded, and the newest build's `rows` equal each table's count, which is what
-- the monitor checks. Written after the swap, so a crash in between costs a repeated build, never
-- a double count.
ATTACH TABLE datasets.companies_house_builds UUID 'f08529d6-b393-5a5c-aeb2-3807bf660649'
(
    loaded_at DateTime,
    product LowCardinality(String) COMMENT 'companies (monthly) or psc (daily)',
    snapshot_date Date COMMENT 'The date in the snapshot''s file name',
    file String COMMENT 'The file inside the zip',
    `table` LowCardinality(String),
    source_rows UInt64,
    rows UInt64
)
ENGINE = MergeTree
ORDER BY (product, loaded_at, `table`)
SETTINGS disk = 'datasets', refresh_parts_interval = 3600;
