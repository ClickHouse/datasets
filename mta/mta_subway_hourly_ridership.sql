-- MTA subway hourly ridership since 2017: entries per station complex, hour, payment method and fare class, from MetroCard and OMNY taps (data.ny.gov t69i-h2me, wujg-7c2s, 5wq4-mkjj).
ATTACH TABLE datasets.mta_subway_hourly_ridership UUID '3b10c3f2-63ff-5d8b-bd57-68cf2c4494c0'
(
    transit_timestamp DateTime('America/New_York') COMMENT 'Start of the hour, New York time',
    transit_mode LowCardinality(String) COMMENT 'subway, tram (Roosevelt Island Tramway) or staten_island_railway',
    station_complex_id LowCardinality(String) COMMENT 'MTA station complex id; mostly numeric, TRAM1/TRAM2 for the tramway',
    station_complex LowCardinality(String),
    borough LowCardinality(String),
    payment_method LowCardinality(String) COMMENT 'metrocard or omny',
    fare_class_category LowCardinality(String),
    ridership UInt32 COMMENT 'Entries (swipes and taps), not exits',
    transfers Int32 COMMENT 'Entries that were free transfers, included in ridership. Signed: the source has a few negative values from May 2026',
    latitude Float64,
    longitude Float64
)
ENGINE = MergeTree
ORDER BY (toStartOfMonth(transit_timestamp), station_complex_id, transit_timestamp)
SETTINGS disk = 'datasets', refresh_parts_interval = 3600;
