-- The constructors' championship at the end of each season, which only exists from 1958.
--
-- From f1db, a community project that rebuilds the whole history on every release. See the
-- dataset README for what is and is not in it.
ATTACH TABLE datasets.f1db_constructor_standings UUID '8945b8c0-2021-5fcb-9795-38abff9aaefe'
(
    year UInt16,
    position_display_order UInt8,
    position_number Nullable(UInt8),
    position_text LowCardinality(String),
    constructor_id LowCardinality(String),
    engine_manufacturer_id LowCardinality(String),
    points Float64,
    championship_won Bool
)
ENGINE = MergeTree
ORDER BY (year, position_display_order)
SETTINGS disk = 'datasets', refresh_parts_interval = 21600;
