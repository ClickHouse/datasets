-- The load ledger: one row per published file.
--
-- A file is a (dataset, state, year) - about 4,600 of them across the OD, RAC and WAC series -
-- and that is the unit of work, because that is how LEHD publishes. `rows` comes from query_log
-- rather than from the loader, so the monitor has two independent counts of the same insert and
-- can catch the failure that is not an error: a gzip that unpacked to nothing and an insert that
-- returned having written none of it.
--
-- `createdate` is LEHD's own vintage stamp, taken from the file's last column. It is the same for
-- every row of a file and is kept here rather than repeated three billion times next door.
ATTACH TABLE datasets.lodes_files UUID '06ced86d-a25d-5405-babd-bab61caadfce'
(
    dataset LowCardinality(String),             -- 'od', 'rac', 'wac' or 'xwalk'
    state LowCardinality(String),
    part LowCardinality(String),                -- 'main'/'aux' for od, '' otherwise
    year UInt16,                                -- 0 for the crosswalk, which has no year
    rows UInt64,                                -- from query_log
    source_rows UInt64,                         -- lines in the CSV, minus the header
    bytes UInt64,                               -- the gzip as published
    createdate UInt32,                          -- LEHD's vintage stamp, YYYYMMDD
    loaded_at DateTime DEFAULT now()
)
ENGINE = ReplacingMergeTree(loaded_at)
ORDER BY (dataset, state, part, year)
SETTINGS disk = 'datasets', refresh_parts_interval = 21600;
