-- Which carriers reach which buildings.
ATTACH TABLE datasets.peeringdb_carrier_facilities UUID 'ec81b76b-e3e6-58bf-8c4f-b54320551799'
(
    carrier_id UInt32,
    fac_id UInt32,
    snapshot_date Date,
    id UInt32,
    name String,
    status LowCardinality(String),
    created Nullable(DateTime),
    updated Nullable(DateTime)
)
ENGINE = MergeTree
ORDER BY (carrier_id, fac_id, snapshot_date)
SETTINGS disk = 'datasets', refresh_parts_interval = 3600;
