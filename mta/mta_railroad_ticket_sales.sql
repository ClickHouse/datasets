-- LIRR and Metro-North ticket sales since 2023 per day, channel, ticket type, origin, destination and selling device (data.ny.gov 5ypk-fceg).
ATTACH TABLE datasets.mta_railroad_ticket_sales UUID 'c7d730e4-0161-5b11-a79c-09e87b378d10'
(
    date Date,
    railroad LowCardinality(String) COMMENT 'LIRR or MNR',
    channel LowCardinality(String),
    sales_pack_id UInt32,
    sale_packet LowCardinality(String),
    article_number UInt32,
    ticket_type LowCardinality(String),
    sold_as LowCardinality(String),
    fare_type LowCardinality(String),
    origin_station_code LowCardinality(String),
    origin_station_name LowCardinality(String),
    origin_station_zone Nullable(UInt16),
    origin_station_branch LowCardinality(String),
    destination_station_code LowCardinality(String),
    destination_station_name LowCardinality(String),
    destination_station_zone Nullable(UInt16),
    destination_station_branch LowCardinality(String),
    via_station_code LowCardinality(String),
    via_station_name LowCardinality(String),
    via_station_zone Nullable(UInt16),
    via_station_branch LowCardinality(String),
    device_station_code LowCardinality(String),
    device_station_name LowCardinality(String),
    device_station_zone Nullable(UInt16),
    device_station_branch LowCardinality(String),
    device_class_type LowCardinality(String),
    number_of_tickets Int32
)
ENGINE = MergeTree
ORDER BY (date, railroad, origin_station_code, destination_station_code)
SETTINGS disk = 'datasets', refresh_parts_interval = 3600;
