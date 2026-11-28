-- MTA subway origin-destination ridership estimates since 2021: average riders per origin complex, destination complex, day of week and hour, per month (data.ny.gov, one dataset per year).
ATTACH TABLE datasets.mta_subway_od_ridership UUID 'f3567bbb-fd12-5076-a27c-eabbe4cc32f5'
(
    year UInt16,
    month UInt8,
    day_of_week LowCardinality(String),
    hour_of_day UInt8,
    timestamp DateTime('America/New_York') COMMENT 'A representative date and hour in the month for this day of week and hour; the estimate is an average over all such hours of the month',
    origin_station_complex_id UInt16,
    origin_station_complex_name LowCardinality(String),
    origin_latitude Float64,
    origin_longitude Float64,
    destination_station_complex_id UInt16,
    destination_station_complex_name LowCardinality(String),
    destination_latitude Float64,
    destination_longitude Float64,
    estimated_average_ridership Float64 COMMENT 'Modelled from entry taps and the next tap of the same card; an average, so fractional'
)
ENGINE = MergeTree
ORDER BY (toStartOfMonth(timestamp), origin_station_complex_id, destination_station_complex_id, timestamp)
SETTINGS disk = 'datasets', refresh_parts_interval = 3600;
