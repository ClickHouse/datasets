SC_ARCHIVE="https://archive.sensor.community"
SC_MIRROR="https://clickhouse-public-datasets.s3.amazonaws.com/sensors/monthly"
SC_STRUCT="sensor_id UInt32, sensor_type String, location UInt32, lat Float32, lon Float32, timestamp DateTime, P1 Float32, P2 Float32, P0 Float32, durP1 Float32, ratioP1 Float32, durP2 Float32, ratioP2 Float32, pressure Float32, altitude Float32, pressure_sealevel Float32, temperature Float32, humidity Float32"
# Every name of the sensor_type enum in sensors.sql except 'other'; anything else maps to 'other'.
SC_TYPES="'BME280', 'BMP180', 'BMP280', 'DHT22', 'DS18B20', 'HPM', 'HTU21D', 'PMS1003', 'PMS3003', 'PMS5003', 'PMS6003', 'PMS7003', 'PPD42NS', 'SDS011', 'SPS30', 'SHT31', 'SHT30', 'SHT35', 'SEN5X', 'SCD30', 'NEXTPM', 'SHT10', 'SHT11', 'SHT15'"
SC_COLUMNS="sensor_id, if(upper(sensor_type) IN ($SC_TYPES), upper(sensor_type), 'other') AS sensor_type, location, lat, lon, timestamp, P1, P2, P0, durP1, ratioP1, durP2, ratioP2, pressure, altitude, pressure_sealevel, temperature, humidity"

# The history up to February 2023 is copied from a ClickHouse Cloud service (SENSORS_CH_* in
# config.env), table default.sensors2. It holds 20,693,971,809 rows, October 2015 to the first
# minutes of 2023-03-01. The service has a second table, default.sensors, with the same rows,
# and it is the worse of the two: its sparse serialization stored -0.0 as the default +0.0, so
# 66 negative zeros lost their sign (checked 2026-11-22 by hashing both tables whole).
#
# Neither is usable as-is after August 2021. Both declare sensor_id UInt16, and Sensor.Community
# ids passed 65535 between 2021-09-14 and 2021-09-29: archive sensor 78585 (an SDS011 in Poland)
# is stored there as 13049, alongside the real DHT22 13049 in the Netherlands. 12.8% of the rows
# of 2022-06 belong to such sensors. Those months come instead from the S3 monthly mirror the
# cloud table was itself loaded from, read as UInt32. Measured on 2022-06, the mirror month and
# the cloud month have the same 365,421,333 rows and the same sensor_id % 65536, type, location
# and timestamp per row; floats differ by one ulp in places, where the old parser rounded "8.612"
# to 8.6119995 and today's gives the correctly rounded 8.612.
SC_CLOUD_TABLE="sensors2"
SC_FIRST_WRAPPED_MONTH="2021-09-01"
SC_LAST_MIRROR_MONTH="2023-02-01"

# sensors_month_rows <YYYY-MM-01>: the cloud table's row count for the month. It is the check for
# both sources, cloud and mirror: the ids differ, the rows do not.
sensors_month_rows() {
    cloud_client --query "SELECT count() FROM \`$CLOUD_DB\`.\`$SC_CLOUD_TABLE\` WHERE timestamp >= toDateTime('$1') AND timestamp < toDateTime('$1') + INTERVAL 1 MONTH"
}

sensors_month_loaded() {
    [ "$(ch_query "SELECT count() > 0 FROM \`$DB\`.sensors WHERE timestamp >= toDateTime('$1') AND timestamp < toDateTime('$1') + INTERVAL 1 MONTH")" = 1 ]
}

# sensors_load_month <YYYY-MM-01>
# One month, all or nothing: it is built in a staging table of its own, its count checked against
# the cloud table's, and only then appended. A failure is undone by dropping the staging table,
# and a month with any rows in the main table is one that was appended whole.
sensors_load_month() {
    local m="$1" s want got
    sensors_month_loaded "$m" && return 0
    want="$(sensors_month_rows "$m")" || die "$m: could not count the cloud month"
    s="$(create_staging sensors "sensors_staging_${m//-/}")"
    if [[ "$m" < "$SC_FIRST_WRAPPED_MONTH" ]]; then
        log "$m: copying $want rows from the cloud service"
        cloud_client --query "SELECT * FROM \`$CLOUD_DB\`.\`$SC_CLOUD_TABLE\` WHERE timestamp >= toDateTime('$m') AND timestamp < toDateTime('$m') + INTERVAL 1 MONTH FORMAT Native" \
            | ch --query "INSERT INTO \`$DB\`.\`$s\` FORMAT Native" \
            || die "$m: the copy from the cloud service failed"
    else
        log "$m: loading $want rows from the S3 mirror (sensor ids above 65535 are wrapped in the cloud table)"
        # The neighbouring months' files too: they overlap by a couple of hours. 2022-08_bme280
        # holds 48 rows of sensor 30343 timestamped 2022-09-01 00:00-01:56, and reading only the
        # 2022-09 files left that month 48 rows short of the cloud table.
        local prev next
        prev="$(date_add "$m" '-1 MONTH')"; next="$(date_add "$m" '1 MONTH')"
        ch_query "INSERT INTO \`$DB\`.\`$s\` SELECT $SC_COLUMNS
            FROM s3('$SC_MIRROR/{${prev:0:7},${m:0:7},${next:0:7}}_*.csv.zst', NOSIGN, 'CSVWithNames', '$SC_STRUCT')
            WHERE timestamp >= toDateTime('$m') AND timestamp < toDateTime('$m') + INTERVAL 1 MONTH
            SETTINGS format_csv_delimiter = ';', input_format_allow_errors_ratio = 0.5, input_format_allow_errors_num = 10000, input_format_parallel_parsing = 0, date_time_input_format = 'best_effort', max_insert_threads = 16" \
            || die "$m: the load from the mirror failed"
    fi
    got="$(table_rows "$s")"
    [ "$got" = "$want" ] || die "$m: staged $got rows, the cloud table has $want; $s is left for inspection"
    append_from_staging sensors "$s"
    log "$m: $(printf "%'d" "$got") rows"
}

# sensors_day_url <YYYY-MM-DD>: the archive keeps the current year at the top level as plain CSV
# and moves past years under /<year>/ as .csv.gz; the old loader knew only the first and would
# have reported every day from 2023 to 2025 as unpublished.
#
# Three tries, a minute apart, before a day counts as unpublished: a day that is "missing" for
# more than three days is skipped, so one failed request must not be able to make it look absent.
sensors_day_url() {
    local d="$1" u try
    for try in 1 2 3; do
        [ "$try" = 1 ] || sleep 60
        for u in "$SC_ARCHIVE/$d/" "$SC_ARCHIVE/${d:0:4}/$d/"; do
            url_exists "$u" && { echo "$u"; return 0; }
        done
    done
    return 1
}

# sensors_load_day <YYYY-MM-DD>: downloads all CSV files of the day from the archive, mirrors them
# as one zstd tar, inserts them. Returns 2 if the day is not published; dies on anything else, so
# a refusing or broken source stops the loader instead of leaving a hole in the table.
#
# Noise (laerm) and radiation sensors are skipped: none of their columns are in this table, so
# they would only add rows of zeros. The cloud and mirror history does not have them either.
sensors_load_day() {
    local d="$1" u n missing round qid
    u="$(sensors_day_url "$d")" || return 2
    rm -rf "$d" && mkdir "$d"
    # The directory exists, so from here a failure is the source's, not an unpublished day. This
    # used to return 2 on an empty listing, and an SSL EOF on the 2023-03-02 index made the
    # populate skip that day as "missing in the archive".
    curl -fsS --retry 5 --retry-all-errors --max-time 600 -o "$d.index" "$u" || die "$d: could not list $u"
    grep -o 'href="[^"?/]*\.csv\(\.gz\)\?"' "$d.index" | sed 's/^href="//; s/"$//' \
        | grep -v -e '_laerm_' -e '_radiation_' > "$d.list" || true
    rm -f "$d.index"
    n="$(wc -l < "$d.list")"
    [ "$n" -gt 100 ] || die "$d: $u lists only $n files"
    # In parallel: one file at a time is ~6 files/s, two hours a day of the archive; 32 at once is
    # about two minutes. curl --retry does not retry every failure, so the missing are fetched again.
    # Each file is written as .part and renamed only when curl exits zero: a transfer cut short
    # leaves a truncated file under its real name otherwise, and it counts as downloaded - seen on
    # 2023-03-02, one .csv.gz of 25,047 stopped at 24,000 bytes and failed the whole insert.
    for round in 1 2 3 4 5; do
        rm -f "$d"/*.part
        missing="$(comm -23 <(sort "$d.list") <(ls "$d" | sort))"
        [ -n "$missing" ] || break
        [ "$round" = 1 ] || log "$d: re-fetching $(wc -l <<<"$missing") file(s), round $round"
        (cd "$d" && xargs -P 32 -I{} sh -c 'curl -s --fail --retry 5 --max-time 600 -o "$1.part" "$2$1" && mv "$1.part" "$1"' _ {} "$u" <<<"$missing") || true
    done
    rm -f "$d"/*.part
    missing="$(comm -23 <(sort "$d.list") <(ls "$d" | sort) | wc -l)"
    [ "$missing" = 0 ] || die "$d: $missing of $n files could not be downloaded from $u"
    tar -cf - "$d" | zstd -q -T0 -o "$d.tar.zst" && r2_upload "$d.tar.zst" "$(r2_raw_prefix "archive/$d.tar.zst")" && rm -f "$d.tar.zst"
    # A day inserts in well under a minute, so an interrupted insert is undone by part name.
    qid="environmental_sensors_${d}_$(date +%s)"
    if ! INSERT_QUERY_ID="$qid" ch_insert_local sensors "
        SELECT $SC_COLUMNS
        FROM file('$d/*.csv*', CSVWithNames, '$SC_STRUCT')
        WHERE toDate(timestamp) = toDate('$d')" \
        --format_csv_delimiter ';' --input_format_allow_errors_ratio 0.5 --input_format_allow_errors_num 100000 --input_format_skip_unknown_fields 1 --input_format_defaults_for_omitted_fields 1 --date_time_input_format best_effort --input_format_csv_empty_as_default 1; then
        drop_parts_of sensors "$qid"
        die "$d: insert failed"
    fi
    rm -rf "$d" "$d.list"
    log "$d: $n files, $(inserted_rows "$qid") rows"
}

# sensors_load_days: every day after max(timestamp) up to yesterday that the archive has. A day
# missing for more than three days is skipped with a warning; a recent one ends the run.
sensors_load_days() {
    local d rc
    d="$(ch_query "SELECT toDate(max(timestamp)) + 1 FROM \`$DB\`.sensors")"
    [ "$d" != "1970-01-02" ] || die "table is empty; run populate first"
    while [ "$d" \< "$(today_utc)" ]; do
        rc=0; sensors_load_day "$d" || rc=$?
        if [ $rc = 2 ]; then
            [ "$(sql_scalar "toDate('$d') < today() - 3")" = 1 ] || { log "$d not published yet"; break; }
            warn "$d missing in the archive; skipping"
        fi
        d="$(date_add "$d" '1 DAY')"
    done
}
