-- MTA bus stops by route and direction for every schedule pick since 2020, with validity dates (data.ny.gov 2ucp-7wg5).
ATTACH TABLE datasets.mta_bus_stops UUID 'df335119-1e72-5ce1-a726-809616e80091'
(
    valid_from Date,
    valid_to Date,
    in_effect Bool,
    route_id LowCardinality(String),
    route_short_name LowCardinality(String),
    route_long_name LowCardinality(String),
    route_description LowCardinality(String),
    route_color LowCardinality(String),
    stop_id LowCardinality(String),
    stop_name LowCardinality(String),
    direction_id LowCardinality(String),
    direction LowCardinality(String),
    revenue_stop LowCardinality(String),
    timepoint LowCardinality(String),
    boarding LowCardinality(String),
    alighting LowCardinality(String),
    is_cbd Bool,
    latitude Float64,
    longitude Float64,
    bundle LowCardinality(String) COMMENT 'Schedule pick'
)
ENGINE = MergeTree
ORDER BY (route_id, valid_from, direction_id, stop_id)
SETTINGS disk = 'datasets', refresh_parts_interval = 3600;
