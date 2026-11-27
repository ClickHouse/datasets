-- The geo-dvf files the dvf table was built from, one row per file, with what was counted in each.
--
-- DVF is rebuilt whole whenever data.gouv.fr publishes a different set of files - twice a year,
-- when the window moves forward six months and the oldest half-year falls out of it - and this
-- table is rebuilt with it. `rows` is counted from the file itself, so the monitor can hold the
-- dvf table to it.
ATTACH TABLE datasets.dvf_files UUID 'b94a514a-7d33-53a3-ad3c-669c7854e196'
(
    source_file String,
    url String,
    bytes UInt64,
    published Nullable(DateTime) COMMENT 'The resource''s last_modified on data.gouv.fr',
    rows UInt64 COMMENT 'Data lines in the file, header excluded',
    mutations UInt64,
    min_date Date,
    max_date Date,
    loaded_at DateTime
)
ENGINE = MergeTree
ORDER BY source_file
SETTINGS disk = 'datasets', refresh_parts_interval = 21600;
