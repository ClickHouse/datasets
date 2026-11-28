-- MTA bus hourly ridership since 2017: boardings per route, hour, payment method and fare class, from MetroCard and OMNY taps (data.ny.gov 98u6-vmgs, kv7t-n8in, gxb3-akrn).
ATTACH TABLE datasets.mta_bus_hourly_ridership UUID '858adc92-ed99-51af-9d8e-c030d253e87e'
(
    transit_timestamp DateTime('America/New_York') COMMENT 'Start of the hour, New York time',
    bus_route LowCardinality(String) COMMENT 'Route, e.g. M15; SBS routes carry a -SBS suffix',
    payment_method LowCardinality(String) COMMENT 'metrocard or omny',
    fare_class_category LowCardinality(String),
    ridership UInt32 COMMENT 'Boardings paid by card or phone; cash and fare evasion are not counted',
    transfers UInt32 COMMENT 'Boardings that were free transfers, included in ridership'
)
ENGINE = MergeTree
ORDER BY (toStartOfMonth(transit_timestamp), bus_route, transit_timestamp)
SETTINGS disk = 'datasets', refresh_parts_interval = 3600;
