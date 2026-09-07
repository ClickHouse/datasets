-- Green (boro) taxi trip records from the TLC monthly files, 2014 onwards.
ATTACH TABLE datasets.nyc_taxi_green UUID '655ac387-d50e-5a8e-92de-860aa86f7308'
(
    vendor_id UInt8,
    pickup_datetime DateTime('America/New_York'),
    dropoff_datetime DateTime('America/New_York'),
    store_and_fwd_flag Bool,
    ratecode_id UInt8,
    pu_location_id UInt16,
    do_location_id UInt16,
    passenger_count UInt8,
    trip_distance Float32,
    fare_amount Float32,
    extra Float32,
    mta_tax Float32,
    tip_amount Float32,
    tolls_amount Float32,
    ehail_fee Float32,
    improvement_surcharge Float32,
    total_amount Float32,
    payment_type UInt8,
    trip_type UInt8,
    congestion_surcharge Float32,
    PROJECTION max_pickup
    (
        SELECT max(pickup_datetime)
    )
)
ENGINE = MergeTree
ORDER BY (pu_location_id, pickup_datetime)
SETTINGS disk = 'datasets', min_bytes_for_wide_part = 1073741824, refresh_parts_interval = 3600;
