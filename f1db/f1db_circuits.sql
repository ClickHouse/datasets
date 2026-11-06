-- Every circuit that has held a championship race, with its coordinates.
--
-- From f1db, a community project that rebuilds the whole history on every release. See the
-- dataset README for what is and is not in it.
ATTACH TABLE datasets.f1db_circuits UUID '970186a4-1572-5d3a-91a7-0fbdd11df2fb'
(
    id String,
    name String,
    full_name String,
    previous_names Nullable(String),
    type String,
    direction String,
    place_name String,
    country_id String,
    latitude Float64,
    longitude Float64,
    length Float64,
    turns UInt8,
    total_races_held UInt8
)
ENGINE = MergeTree
ORDER BY (id)
SETTINGS disk = 'datasets', refresh_parts_interval = 43200;
