-- MTA subway monthly ridership per station complex since February 2017 (data.ny.gov ak4z-sape).
ATTACH TABLE datasets.mta_subway_station_monthly_ridership UUID 'a2ba21f8-0e34-56c0-89a2-ecb70899ae00'
(
    month Date,
    station_complex_id LowCardinality(String),
    station_complex LowCardinality(String),
    borough LowCardinality(String),
    ridership UInt32,
    transfers UInt32,
    latitude Float64,
    longitude Float64
)
ENGINE = MergeTree
ORDER BY (station_complex_id, month)
SETTINGS disk = 'datasets', refresh_parts_interval = 3600;
