-- MTA bus route shapes for every schedule pick since 2021, with validity dates and the geometry of each shape (data.ny.gov bzwk-3hb4).
ATTACH TABLE datasets.mta_bus_routes UUID '59a99fbb-a396-5ba8-84e9-5bad82dd080f'
(
    valid_from Date,
    valid_to Date,
    in_effect Bool,
    route_id LowCardinality(String),
    route_short_name LowCardinality(String),
    route_long_name LowCardinality(String),
    route_description LowCardinality(String),
    trip_type UInt8,
    route_type LowCardinality(String),
    bundle LowCardinality(String),
    route_color LowCardinality(String),
    direction_id LowCardinality(String),
    direction LowCardinality(String),
    shape_id String,
    vertices UInt32 COMMENT 'Points of the MTA shape; the published geometry is simplified and usually has fewer',
    shape_length Float64 COMMENT 'Feet',
    min_longitude Float64,
    min_latitude Float64,
    max_longitude Float64,
    max_latitude Float64,
    geometry MultiLineString COMMENT 'Longitude, latitude'
)
ENGINE = MergeTree
ORDER BY (route_id, valid_from, shape_id)
SETTINGS disk = 'datasets', refresh_parts_interval = 3600;
