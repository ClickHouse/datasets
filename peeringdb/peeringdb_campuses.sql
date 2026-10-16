-- Campuses: groups of facilities close enough together to be cross-connected as one site.
ATTACH TABLE datasets.peeringdb_campuses UUID '841455d3-598b-50be-9853-81e3c411b43f'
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
    status LowCardinality(String),
    created Nullable(DateTime),
    updated Nullable(DateTime)
)
ENGINE = MergeTree
ORDER BY (id, snapshot_date)
SETTINGS disk = 'datasets', refresh_parts_interval = 3600;
