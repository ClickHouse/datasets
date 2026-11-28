-- MTA Bridges and Tunnels hourly reconciled crossings 2019-2024, with transaction type and revenue collected (data.ny.gov rtih-nq26).
ATTACH TABLE datasets.mta_bridge_tunnel_reconciled_crossings UUID '36c429b5-d064-5969-88d1-e415f88d4fdb'
(
    transit_timestamp DateTime('America/New_York') COMMENT 'Start of the hour, New York time',
    date Date,
    hour UInt8,
    facility_id LowCardinality(String),
    facility LowCardinality(String),
    direction LowCardinality(String),
    vehicle_class LowCardinality(String),
    vehicle_class_description LowCardinality(String),
    vehicle_class_category LowCardinality(String),
    payment_method LowCardinality(String),
    transaction_type LowCardinality(String),
    traffic_count Int32,
    revenue_collected Float64 COMMENT 'US dollars'
)
ENGINE = MergeTree
ORDER BY (toStartOfMonth(transit_timestamp), facility_id, transit_timestamp)
SETTINGS disk = 'datasets', refresh_parts_interval = 3600;
