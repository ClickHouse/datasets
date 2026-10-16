-- The load ledger for every CAIDA file this dataset reads.
--
-- 'days' carries the snapshot dates a unit loaded. For the single-file kinds that is one date; for
-- prefix2as, where a unit is a month of daily files, it is every day in it - the current month is
-- never finished, so the loader returns to it and takes only the days that are new. Nothing is
-- deleted and nothing is read twice.
ATTACH TABLE datasets.caida_files UUID '32bcf9b2-fd77-5cf7-b620-7e569139e65b'
(
    kind LowCardinality(String),                -- as_relationships_1, as_relationships_2,
                                                -- as_organizations, prefix2as_v4, prefix2as_v6, ixps
    stem String,                                -- the unit: a file date, or YYYYMM for prefix2as
    days Array(Date),
    rows_loaded UInt64,
    loaded_at DateTime DEFAULT now()
)
ENGINE = ReplacingMergeTree(loaded_at)
ORDER BY (kind, stem)
SETTINGS disk = 'datasets', refresh_parts_interval = 3600;
