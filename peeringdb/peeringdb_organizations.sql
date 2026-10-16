-- The companies behind the networks, exchanges and facilities. org_id is the join that ties a
-- network to the exchange its owner also runs.
ATTACH TABLE datasets.peeringdb_organizations UUID 'ecb16016-1a98-5238-86a1-c1f68078deab'
(
    id UInt32,
    snapshot_date Date,
    name String,
    name_long String,
    aka String,
    website String,
    city String,
    state String,
    zipcode String,
    country LowCardinality(String),
    latitude Nullable(Float64),
    longitude Nullable(Float64),
    status LowCardinality(String),
    created Nullable(DateTime),
    updated Nullable(DateTime)
)
ENGINE = MergeTree
ORDER BY (id, snapshot_date)
SETTINGS disk = 'datasets', refresh_parts_interval = 3600;
