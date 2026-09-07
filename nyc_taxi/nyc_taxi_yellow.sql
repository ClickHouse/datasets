-- Yellow taxi trip records from the TLC monthly files, 2011 onwards (locations as taxi zone ids).
ATTACH TABLE datasets.nyc_taxi_yellow UUID 'a22f1a34-b235-5b68-8444-86cd6e59d817'
(
    vendor_id UInt8,
    pickup_datetime DateTime('America/New_York'),
    dropoff_datetime DateTime('America/New_York'),
    passenger_count UInt8,
    trip_distance Float32,
    ratecode_id UInt8,
    store_and_fwd_flag Bool,
    pu_location_id UInt16,
    do_location_id UInt16,
    payment_type UInt8,
    fare_amount Float32,
    extra Float32,
    mta_tax Float32,
    tip_amount Float32,
    tolls_amount Float32,
    improvement_surcharge Float32,
    total_amount Float32,
    congestion_surcharge Float32,
    airport_fee Float32,
    PROJECTION max_pickup
    (
        SELECT max(pickup_datetime)
    )
)
ENGINE = MergeTree
ORDER BY (pu_location_id, pickup_datetime)
SETTINGS disk = 'datasets', min_bytes_for_wide_part = 1073741824, refresh_parts_interval = 3600;
