-- Which exchanges are in which buildings. An exchange can span twenty of them.
ATTACH TABLE datasets.peeringdb_ix_facilities UUID '98e251c6-7871-5417-8243-38ded9f4578e'
(
    ix_id UInt32,
    fac_id UInt32,
    snapshot_date Date,
    id UInt32,
    name String,
    city String,
    country LowCardinality(String),
    status LowCardinality(String),
    created Nullable(DateTime),
    updated Nullable(DateTime)
)
ENGINE = MergeTree
ORDER BY (ix_id, fac_id, snapshot_date)
SETTINGS disk = 'datasets', refresh_parts_interval = 3600;
