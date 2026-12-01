TLC="https://d37ci6vzurychx.cloudfront.net/trip-data"

# Columns are read as Nullable(Float64)/String because the parquet types vary between months.
yellow_select() { cat <<SQL
SELECT toUInt8OrZero(toString(VendorID)) AS vendor_id,
    toDateTime(tpep_pickup_datetime, 'America/New_York') AS pickup_datetime, toDateTime(tpep_dropoff_datetime, 'America/New_York') AS dropoff_datetime,
    toUInt8(least(ifNull(passenger_count, 0), 255)) AS passenger_count, toFloat32(ifNull(trip_distance, 0)) AS trip_distance,
    toUInt8(least(ifNull(RatecodeID, 0), 255)) AS ratecode_id, store_and_fwd_flag = 'Y' AS store_and_fwd_flag,
    toUInt16(ifNull(PULocationID, 0)) AS pu_location_id, toUInt16(ifNull(DOLocationID, 0)) AS do_location_id,
    toUInt8(least(ifNull(payment_type, 0), 255)) AS payment_type,
    toFloat32(ifNull(fare_amount, 0)) AS fare_amount, toFloat32(ifNull(extra, 0)) AS extra, toFloat32(ifNull(mta_tax, 0)) AS mta_tax,
    toFloat32(ifNull(tip_amount, 0)) AS tip_amount, toFloat32(ifNull(tolls_amount, 0)) AS tolls_amount,
    toFloat32(ifNull(improvement_surcharge, 0)) AS improvement_surcharge, toFloat32(ifNull(total_amount, 0)) AS total_amount,
    toFloat32(ifNull(congestion_surcharge, 0)) AS congestion_surcharge, toFloat32(ifNull(airport_fee, 0)) AS airport_fee
FROM file('$1', Parquet, 'VendorID Nullable(Float64), tpep_pickup_datetime Nullable(DateTime64(6)), tpep_dropoff_datetime Nullable(DateTime64(6)), passenger_count Nullable(Float64), trip_distance Nullable(Float64), RatecodeID Nullable(Float64), store_and_fwd_flag Nullable(String), PULocationID Nullable(Float64), DOLocationID Nullable(Float64), payment_type Nullable(Float64), fare_amount Nullable(Float64), extra Nullable(Float64), mta_tax Nullable(Float64), tip_amount Nullable(Float64), tolls_amount Nullable(Float64), improvement_surcharge Nullable(Float64), total_amount Nullable(Float64), congestion_surcharge Nullable(Float64), airport_fee Nullable(Float64)')
WHERE tpep_pickup_datetime IS NOT NULL AND toYYYYMM(toDateTime(tpep_pickup_datetime, 'America/New_York')) = $2
SQL
}
green_select() { cat <<SQL
SELECT toUInt8OrZero(toString(VendorID)) AS vendor_id,
    toDateTime(lpep_pickup_datetime, 'America/New_York') AS pickup_datetime, toDateTime(lpep_dropoff_datetime, 'America/New_York') AS dropoff_datetime,
    store_and_fwd_flag = 'Y' AS store_and_fwd_flag, toUInt8(least(ifNull(RatecodeID, 0), 255)) AS ratecode_id,
    toUInt16(ifNull(PULocationID, 0)) AS pu_location_id, toUInt16(ifNull(DOLocationID, 0)) AS do_location_id,
    toUInt8(least(ifNull(passenger_count, 0), 255)) AS passenger_count, toFloat32(ifNull(trip_distance, 0)) AS trip_distance,
    toFloat32(ifNull(fare_amount, 0)) AS fare_amount, toFloat32(ifNull(extra, 0)) AS extra, toFloat32(ifNull(mta_tax, 0)) AS mta_tax,
    toFloat32(ifNull(tip_amount, 0)) AS tip_amount, toFloat32(ifNull(tolls_amount, 0)) AS tolls_amount, toFloat32(ifNull(ehail_fee, 0)) AS ehail_fee,
    toFloat32(ifNull(improvement_surcharge, 0)) AS improvement_surcharge, toFloat32(ifNull(total_amount, 0)) AS total_amount,
    toUInt8(least(ifNull(payment_type, 0), 255)) AS payment_type, toUInt8(least(ifNull(trip_type, 0), 255)) AS trip_type,
    toFloat32(ifNull(congestion_surcharge, 0)) AS congestion_surcharge
FROM file('$1', Parquet, 'VendorID Nullable(Float64), lpep_pickup_datetime Nullable(DateTime64(6)), lpep_dropoff_datetime Nullable(DateTime64(6)), store_and_fwd_flag Nullable(String), RatecodeID Nullable(Float64), PULocationID Nullable(Float64), DOLocationID Nullable(Float64), passenger_count Nullable(Float64), trip_distance Nullable(Float64), fare_amount Nullable(Float64), extra Nullable(Float64), mta_tax Nullable(Float64), tip_amount Nullable(Float64), tolls_amount Nullable(Float64), ehail_fee Nullable(Float64), improvement_surcharge Nullable(Float64), total_amount Nullable(Float64), payment_type Nullable(Float64), trip_type Nullable(Float64), congestion_surcharge Nullable(Float64)')
WHERE lpep_pickup_datetime IS NOT NULL AND toYYYYMM(toDateTime(lpep_pickup_datetime, 'America/New_York')) = $2
SQL
}
fhvhv_select() { cat <<SQL
SELECT ifNull(hvfhs_license_num, '') AS hvfhs_license_num, ifNull(dispatching_base_num, '') AS dispatching_base_num, ifNull(originating_base_num, '') AS originating_base_num,
    toDateTime(ifNull(request_datetime, pickup_datetime), 'America/New_York') AS request_datetime, toDateTime(ifNull(on_scene_datetime, pickup_datetime), 'America/New_York') AS on_scene_datetime,
    toDateTime(pickup_datetime, 'America/New_York') AS pickup_datetime, toDateTime(dropoff_datetime, 'America/New_York') AS dropoff_datetime,
    toUInt16(ifNull(PULocationID, 0)) AS pu_location_id, toUInt16(ifNull(DOLocationID, 0)) AS do_location_id,
    toFloat32(ifNull(trip_miles, 0)) AS trip_miles, toUInt32(greatest(ifNull(trip_time, 0), 0)) AS trip_time,
    toFloat32(ifNull(base_passenger_fare, 0)) AS base_passenger_fare, toFloat32(ifNull(tolls, 0)) AS tolls, toFloat32(ifNull(bcf, 0)) AS bcf,
    toFloat32(ifNull(sales_tax, 0)) AS sales_tax, toFloat32(ifNull(congestion_surcharge, 0)) AS congestion_surcharge, toFloat32(ifNull(airport_fee, 0)) AS airport_fee,
    toFloat32(ifNull(tips, 0)) AS tips, toFloat32(ifNull(driver_pay, 0)) AS driver_pay,
    shared_request_flag = 'Y' AS shared_request_flag, shared_match_flag = 'Y' AS shared_match_flag, access_a_ride_flag = 'Y' AS access_a_ride_flag,
    wav_request_flag = 'Y' AS wav_request_flag, wav_match_flag = 'Y' AS wav_match_flag
FROM file('$1', Parquet, 'hvfhs_license_num Nullable(String), dispatching_base_num Nullable(String), originating_base_num Nullable(String), request_datetime Nullable(DateTime64(6)), on_scene_datetime Nullable(DateTime64(6)), pickup_datetime Nullable(DateTime64(6)), dropoff_datetime Nullable(DateTime64(6)), PULocationID Nullable(Float64), DOLocationID Nullable(Float64), trip_miles Nullable(Float64), trip_time Nullable(Float64), base_passenger_fare Nullable(Float64), tolls Nullable(Float64), bcf Nullable(Float64), sales_tax Nullable(Float64), congestion_surcharge Nullable(Float64), airport_fee Nullable(Float64), tips Nullable(Float64), driver_pay Nullable(Float64), shared_request_flag Nullable(String), shared_match_flag Nullable(String), access_a_ride_flag Nullable(String), wav_request_flag Nullable(String), wav_match_flag Nullable(String)')
WHERE pickup_datetime IS NOT NULL AND toYYYYMM(toDateTime(pickup_datetime, 'America/New_York')) = $2
SQL
}

# tlc_load_month <yellow|green|fhvhv> <YYYY-MM-01>: download, mirror, append the month atomically through a staging table. Returns 2 if not published.
tlc_load_month() {
    local kind="$1" m="$2" ym p f
    ym="$(sql_scalar "formatDateTime(toDate('$m'), '%Y-%m')")"; p="$(sql_scalar "toYYYYMM(toDate('$m'))")"
    f="${kind}_tripdata_${ym}.parquet"
    url_exists "$TLC/$f" || return 2
    fetch "$TLC/$f" "$f"
    r2_upload "$f" "$(r2_raw_prefix "tlc/$f")"
    local s; s="$(create_staging "nyc_taxi_$kind")"
    ch_insert_local "$s" "$("${kind}_select" "$f" "$p")" --input_format_parquet_allow_missing_columns 1 --input_format_parquet_case_insensitive_column_matching 1
    append_from_staging "nyc_taxi_$kind" "$s"
    local _rc=$?
    # Keep the status of the work above: cleanup must not become this function's answer.
    # The caller resumes from a cursor it reads out of the table itself, and it already has
    # `elif [ $rc != 0 ]; then die` for a real failure - a branch that could never be reached
    # while a succeeding `rm` reported the whole function a success. So a failed insert was
    # logged as loaded, the loop moved to the next unit, and as soon as one of those landed the
    # cursor was past the failed unit for good: the permanent silent hole a cursor cannot go
    # back for, which is what ledgers were introduced elsewhere to avoid. adsb lost three days
    # to the same masking on 2026-11-30; see adsblol_load_day.
    rm -f "$f"
    return "$_rc"
}
tlc_first_month() { case "$1" in yellow) echo 2011-01-01 ;; green) echo 2014-01-01 ;; fhvhv) echo 2019-02-01 ;; esac; }
# Loads all months of a kind after the last loaded month (max(pickup_datetime) via the projection); stops at the first unpublished month.
tlc_catch_up() {
    local kind="$1" m
    m="$(ch_query "SELECT if(count() = 0, toDate('$(tlc_first_month "$kind")'), toStartOfMonth(toDate(max(pickup_datetime))) + INTERVAL 1 MONTH) FROM \`$DB\`.nyc_taxi_$kind")"
    while [ "$m" \< "$(sql_scalar "toStartOfMonth(today())")" ]; do
        rc=0; tlc_load_month "$kind" "$m" || rc=$?
        if [ $rc = 2 ]; then log "$kind $m not published yet"; break; elif [ $rc != 0 ]; then die "failed to load $kind $m"; fi
        log "loaded $kind $m ($(table_rows "nyc_taxi_$kind") rows total)"
        m="$(date_add "$m" '1 MONTH')"
    done
}
