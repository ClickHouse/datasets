-- What of OpenINTEL is in these tables. A load takes one month of one measurement at a time, and a
-- row lands here once that month's records are in, so this is the loader's memory across runs and
-- the honest answer to how much of the 25 TB has arrived.
ATTACH TABLE datasets.openintel_loads UUID 'ca323980-729a-5f26-bcdb-8eb3849c670d'
(
    unit String,                             -- the object prefix loaded in one go, at object.openintel.nl
    dataset LowCardinality(String),          -- 'fdns', 'cctld', 'rir_rdns', 'rir_whois', 'ptl', 'atl'
    source LowCardinality(String),           -- the measurement it belongs to, where there is one
    objects UInt32,                          -- how many source objects the unit covered
    bytes UInt64,                            -- and how many bytes they were
    rows UInt64,                             -- what we inserted from them
    loaded_at DateTime
)
-- Replacing, so that redoing a month leaves one row rather than two.
ENGINE = ReplacingMergeTree(loaded_at)
ORDER BY unit
SETTINGS disk = 'datasets', min_bytes_for_wide_part = '1Gi', refresh_parts_interval = 3600;
