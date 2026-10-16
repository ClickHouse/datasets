-- Which networks are in which buildings.
ATTACH TABLE datasets.peeringdb_net_facilities UUID '48d398ef-882c-5ce8-a85d-74f436616c39'
(
    net_id UInt32,
    fac_id UInt32,
    snapshot_date Date,
    id UInt32,
    local_asn UInt32,
    name String,
    city String,
    country LowCardinality(String),
    status LowCardinality(String),
    created Nullable(DateTime),
    updated Nullable(DateTime)
)
ENGINE = MergeTree
ORDER BY (net_id, fac_id, snapshot_date)
SETTINGS disk = 'datasets', refresh_parts_interval = 3600;
