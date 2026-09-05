-- Overture Maps buildings: the centroid of every building footprint on Earth (2.5 billion) with class, height and floors.
ATTACH TABLE datasets.overture_buildings UUID '75135ffb-cd9d-5307-95e0-50a34c2f7e00'
(
    mercator_x UInt32 MATERIALIZED 0xFFFFFFFF * ((lon + 180) / 360),
    mercator_y UInt32 MATERIALIZED 0xFFFFFFFF * (1/2 - log(tan((least(greatest(lat, -85.0511), 85.0511) + 90) / 360 * pi())) / 2 / pi()),
    INDEX idx_x (mercator_x) TYPE minmax,
    INDEX idx_y (mercator_y) TYPE minmax,
    lat Float64,
    lon Float64,
    name String,
    class LowCardinality(String),
    subtype LowCardinality(String),
    height Float32,
    num_floors Int16,
    roof_shape LowCardinality(String)
)
ENGINE = MergeTree
PARTITION BY intDiv(mercator_x, 536870912)
ORDER BY mortonEncode(mercator_x, mercator_y)
SETTINGS disk = 'datasets', refresh_parts_interval = 60;
