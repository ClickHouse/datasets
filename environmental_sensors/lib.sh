SC_ARCHIVE="https://archive.sensor.community"
SC_MIRROR="https://clickhouse-public-datasets.s3.amazonaws.com/sensors/monthly"
SC_STRUCT="sensor_id UInt16, sensor_type String, location UInt32, lat Float32, lon Float32, timestamp DateTime, P1 Float32, P2 Float32, P0 Float32, durP1 Float32, ratioP1 Float32, durP2 Float32, ratioP2 Float32, pressure Float32, altitude Float32, pressure_sealevel Float32, temperature Float32, humidity Float32"
SC_TYPES="'BME280', 'BMP180', 'BMP280', 'DHT22', 'DS18B20', 'HPM', 'HTU21D', 'PMS1003', 'PMS3003', 'PMS5003', 'PMS6003', 'PMS7003', 'PPD42NS', 'SDS011'"
# sensors_load_day <YYYY-MM-DD>: downloads all CSV files of the day from the archive, mirrors them as one zstd tar, inserts them. Returns 2 if the day is not published.
sensors_load_day() {
    local d="$1"
    url_exists "$SC_ARCHIVE/$d/" || return 2
    rm -rf "$d" && mkdir "$d"
    (cd "$d" && wget -q --recursive --no-parent --no-directories --accept '*.csv' --level 1 "$SC_ARCHIVE/$d/") || true
    local n; n="$(find "$d" -name '*.csv' | wc -l)"
    [ "$n" -gt 100 ] || { rm -rf "$d"; return 2; }
    tar -cf - "$d" | zstd -q -T0 -o "$d.tar.zst" && r2_upload "$d.tar.zst" "$(r2_raw_prefix "archive/$d.tar.zst")" && rm -f "$d.tar.zst"
    ch_insert_local sensors "
        SELECT sensor_id, if(upper(sensor_type) IN ($SC_TYPES), upper(sensor_type), 'other') AS sensor_type, location, lat, lon, timestamp, P1, P2, P0, durP1, ratioP1, durP2, ratioP2, pressure, altitude, pressure_sealevel, temperature, humidity
        FROM file('$d/*.csv', CSVWithNames, '$SC_STRUCT')
        WHERE toDate(timestamp) = toDate('$d')" \
        --format_csv_delimiter ';' --input_format_allow_errors_ratio 0.5 --input_format_allow_errors_num 100000 --input_format_skip_unknown_fields 1 --input_format_defaults_for_omitted_fields 1 --date_time_input_format best_effort --input_format_csv_empty_as_default 1
    rm -rf "$d"
    log "$d: $n files"
}
