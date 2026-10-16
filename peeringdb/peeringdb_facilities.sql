-- Colocation facilities: the buildings networks put equipment in. net_count, ix_count and
-- carrier_count are PeeringDB's own counts of who is there, which is the quickest measure of how
-- important a building is to the internet.
ATTACH TABLE datasets.peeringdb_facilities UUID 'fe5a5904-c153-52b4-9811-4e7e3f42e5ba'
(
    id UInt32,
    snapshot_date Date,
    org_id UInt32,
    name String,
    name_long String,
    aka String,
    website String,
    city String,
    state String,
    zipcode String,
    country LowCardinality(String),
    region_continent LowCardinality(String),
    latitude Nullable(Float64),
    longitude Nullable(Float64),
    clli String,                                -- the telco building codes, where they exist
    npanxx String,
    rencode String,
    campus_id UInt32,
    net_count UInt32,
    ix_count UInt32,
    carrier_count UInt32,
    status LowCardinality(String),
    created Nullable(DateTime),
    updated Nullable(DateTime)
)
ENGINE = MergeTree
ORDER BY (id, snapshot_date)
SETTINGS disk = 'datasets', refresh_parts_interval = 3600;
