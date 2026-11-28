-- MTA Bridges and Tunnels hourly crossings since 2019 per facility, direction, payment method and vehicle class (data.ny.gov ebfx-2m7v).
ATTACH TABLE datasets.mta_bridge_tunnel_crossings UUID 'e91d8dca-0aa5-5bef-abc5-f4fd444133a1'
(
    transit_timestamp DateTime('UTC') COMMENT 'Start of the hour in UTC (this dataset gives it in UTC; date and hour are local)',
    date Date COMMENT 'Local date',
    hour UInt8 COMMENT 'Local hour',
    facility_id LowCardinality(String),
    facility LowCardinality(String),
    direction LowCardinality(String),
    payment_method LowCardinality(String) COMMENT 'E-ZPass or Tolls by Mail',
    vehicle_class UInt16,
    vehicle_class_description LowCardinality(String),
    vehicle_class_category LowCardinality(String),
    traffic_count UInt32
)
ENGINE = MergeTree
ORDER BY (toStartOfMonth(transit_timestamp), facility_id, transit_timestamp)
SETTINGS disk = 'datasets', refresh_parts_interval = 3600;
