-- The drivers' championship at the end of each season.
--
-- From f1db, a community project that rebuilds the whole history on every release. See the
-- dataset README for what is and is not in it.
ATTACH TABLE datasets.f1db_driver_standings UUID '4f68d091-13af-550d-b208-91279842b244'
(
    year UInt16,
    position_display_order UInt8,
    position_number Nullable(UInt8),
    position_text LowCardinality(String),
    driver_id String,
    points Float64,
    championship_won Bool
)
ENGINE = MergeTree
ORDER BY (year, position_display_order)
SETTINGS disk = 'datasets', refresh_parts_interval = 43200;
