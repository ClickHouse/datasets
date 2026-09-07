-- High-volume for-hire vehicle trips (Uber, Lyft, Via, Juno) from the TLC monthly files, February 2019 onwards.
ATTACH TABLE datasets.nyc_taxi_fhvhv UUID '51cb115a-baf8-5a12-adfe-f4a1a3374d4f'
(
    hvfhs_license_num LowCardinality(String),
    dispatching_base_num LowCardinality(String),
    originating_base_num LowCardinality(String),
    request_datetime DateTime('America/New_York'),
    on_scene_datetime DateTime('America/New_York'),
    pickup_datetime DateTime('America/New_York'),
    dropoff_datetime DateTime('America/New_York'),
    pu_location_id UInt16,
    do_location_id UInt16,
    trip_miles Float32,
    trip_time UInt32,
    base_passenger_fare Float32,
    tolls Float32,
    bcf Float32,
    sales_tax Float32,
    congestion_surcharge Float32,
    airport_fee Float32,
    tips Float32,
    driver_pay Float32,
    shared_request_flag Bool,
    shared_match_flag Bool,
    access_a_ride_flag Bool,
    wav_request_flag Bool,
    wav_match_flag Bool,
    PROJECTION max_pickup
    (
        SELECT max(pickup_datetime)
    )
)
ENGINE = MergeTree
ORDER BY (pu_location_id, pickup_datetime)
SETTINGS disk = 'datasets', min_bytes_for_wide_part = 1073741824, refresh_parts_interval = 3600;
