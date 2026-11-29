-- The load ledger: one row per unit of a build. A unit is the entries whose auid starts with two
-- given hex digits (aflow:0a...), 1/256 of AFLOW, fetched from AFLUX as sixteen requests of one more
-- digit each. `rows` is the number of distinct entries (auids) AFLUX returned for the unit and
-- `fetched` the number of records, which can be larger: AFLUX occasionally returns an entry twice.
-- `source_total` is the AFLUX count of all entries when the build started, which the finished build
-- is held to.
ATTACH TABLE datasets.aflow_slices UUID '272cf32b-8bba-5f4c-ac02-1fc378e180dc'
(
    build String COMMENT 'The build this unit belongs to: the UTC time it started',
    prefix String COMMENT 'Two hex digits, 00 to ff',
    rows UInt64 COMMENT 'Distinct entries',
    fetched UInt64 COMMENT 'Records as returned, duplicates included',
    bytes UInt64 COMMENT 'JSON as downloaded',
    source_total UInt64,
    swapped UInt8 COMMENT '1 once the build has been swapped into aflow_entries (written on one extra row, prefix ''all'')',
    loaded_at DateTime('UTC') DEFAULT now()
)
ENGINE = MergeTree
ORDER BY (build, prefix)
SETTINGS disk = 'datasets', refresh_parts_interval = 86400;
