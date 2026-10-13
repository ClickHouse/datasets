-- The load ledger: one row per unit of work that has been downloaded, parsed and inserted.
--
-- A unit is a day of GDELT 2.0 (96 fifteen-minute files of one kind) or a single 1.0 file, which
-- may cover a year, a month or a day. GDELT is 1.22 million files in total; a job that size will
-- be interrupted many times, and remembering units is the only cheap way to resume it.
--
-- rows_loaded is per unit rather than per file because that is what can actually be measured: a
-- unit is inserted in one statement, so the count comes from query_log. It is what makes a short
-- load visible instead of silent.
ATTACH TABLE datasets.gdelt_files UUID 'c7df72cf-af84-5675-b677-33a17d988865'
(
    kind LowCardinality(String),              -- events, mentions, gkg, gkg_v1
    version LowCardinality(String),           -- 1.0 or 2.0
    stem String,                              -- the unit: YYYY, YYYYMM or YYYYMMDD
    files UInt32,                             -- source files in the unit
    compressed_bytes UInt64,
    rows_loaded UInt64,
    loaded_at DateTime DEFAULT now()
)
ENGINE = ReplacingMergeTree(loaded_at)
ORDER BY (kind, version, stem)
SETTINGS disk = 'datasets', refresh_parts_interval = 300;
