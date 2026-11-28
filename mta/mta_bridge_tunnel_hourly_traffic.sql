-- MTA Bridges and Tunnels hourly traffic 2010-2025 per toll plaza and direction, E-ZPass and cash or tolls by mail (data.ny.gov qzve-kjga).
ATTACH TABLE datasets.mta_bridge_tunnel_hourly_traffic UUID 'b67eaaa1-1ee1-5135-9ff3-a27b91f2b47f'
(
    plaza_id UInt16,
    date Date,
    hour UInt8,
    direction LowCardinality(String) COMMENT 'I (inbound) or O (outbound)',
    vehicles_e_zpass UInt32,
    vehicles_vtoll UInt32 COMMENT 'Cash, later tolls by mail'
)
ENGINE = MergeTree
ORDER BY (date, plaza_id, hour, direction)
SETTINGS disk = 'datasets', refresh_parts_interval = 3600;
