#!/usr/bin/env bash
# runner: inline
# mode: once
# timeout: 240h
# Loads the ISD archive year by year (1901-2025, resumable) from the NOAA bucket and computes the per-station climatology.
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
ensure_prereqs clickhouse
create_tables
SCHEMA='STATION String, DATE String, SOURCE String, LATITUDE String, LONGITUDE String, ELEVATION String, NAME String, REPORT_TYPE String, CALL_SIGN String, QUALITY_CONTROL String, WND String, CIG String, VIS String, TMP String, DEW String, SLP String, AA1 String, AA2 String, AA3 String, AJ1 String, AY1 String, AY2 String, GA1 String, GA2 String, GA3 String, GE1 String, GF1 String, IA1 String, KA1 String, KA2 String, MA1 String, MD1 String, MW1 String, OC1 String, OD1 String, SA1 String, UA1 String, REM String, EQD String'
for y in $(seq "${ISD_FROM_YEAR:-1901}" 2025); do
    [ "$(ch_query "SELECT count() FROM system.parts WHERE database = '$DB' AND table = 'isd' AND active AND partition = '$y'")" = 0 ] || continue
    log "loading year $y"
    s="$(create_staging isd)"
    ch_query "INSERT INTO \`$DB\`.\`$s\` (timestamp, lat, lon, station, name, elevation, report_type, call_sign, quality_control, wind_direction, wind_speed, wind_gust, temperature, dew_point, pressure, station_pressure, visibility, ceiling, cloud_cover, cloud_base, precipitation, snow_depth, sea_surface_temp, present_weather, pressure_tendency)
    SELECT
        toDateTime64(ifNull(toDate32OrNull(substring(DATE, 1, 10)), toDate32('1970-01-01')), 0) + (toInt32OrZero(substring(DATE, 12, 2)) * 3600 + toInt32OrZero(substring(DATE, 15, 2)) * 60 + toInt32OrZero(substring(DATE, 18, 2))) AS timestamp,
        toFloat64OrZero(LATITUDE) AS lat, toFloat64OrZero(LONGITUDE) AS lon, STATION AS station, NAME AS name, nullIf(toFloat32OrNull(ELEVATION), 9999) AS elevation,
        REPORT_TYPE, CALL_SIGN, QUALITY_CONTROL,
        nullIf(toInt16OrNull(splitByChar(',', WND)[1]), 999) AS wind_direction, nullIf(toInt32OrNull(splitByChar(',', WND)[4]), 9999) / 10.0 AS wind_speed,
        if(OC1 = '', NULL, nullIf(toInt32OrNull(splitByChar(',', OC1)[1]), 9999) / 10.0) AS wind_gust,
        nullIf(toInt32OrNull(splitByChar(',', TMP)[1]), 9999) / 10.0 AS temperature, nullIf(toInt32OrNull(splitByChar(',', DEW)[1]), 9999) / 10.0 AS dew_point,
        nullIf(toInt32OrNull(splitByChar(',', SLP)[1]), 99999) / 10.0 AS pressure, if(MA1 = '', NULL, nullIf(toInt32OrNull(splitByChar(',', MA1)[3]), 99999) / 10.0) AS station_pressure,
        nullIf(toInt32OrNull(splitByChar(',', VIS)[1]), 999999) / 1000.0 AS visibility, nullIf(toInt32OrNull(splitByChar(',', CIG)[1]), 99999) AS ceiling,
        multiIf(GA1 = '', NULL, splitByChar(',', GA1)[1] = '99', NULL, least(toInt32OrZero(splitByChar(',', GA1)[1]), 8) / 8.0 * 100) AS cloud_cover,
        if(GA1 = '', NULL, nullIf(toInt32OrNull(splitByChar(',', GA1)[3]), 99999)) AS cloud_base,
        multiIf(AA1 = '', NULL, splitByChar(',', AA1)[2] = '9999', NULL, toFloat32(toInt32OrZero(splitByChar(',', AA1)[2])) / 10.0 / greatest(toInt32OrZero(splitByChar(',', AA1)[1]), 1)) AS precipitation,
        if(AJ1 = '', NULL, nullIf(toInt32OrNull(splitByChar(',', AJ1)[1]), 9999)) AS snow_depth,
        if(SA1 = '', NULL, nullIf(toInt32OrNull(splitByChar(',', SA1)[1]), 9999) / 10.0) AS sea_surface_temp,
        if(MW1 = '', NULL, toInt16OrNull(splitByChar(',', MW1)[1])) AS present_weather,
        multiIf(MD1 = '', NULL, splitByChar(',', MD1)[3] IN ('999', ''), NULL, toFloat32(toInt32OrZero(splitByChar(',', MD1)[3])) / 10.0 * if(toInt32OrZero(splitByChar(',', MD1)[1]) >= 5, -1, 1)) AS pressure_tendency
    FROM s3('https://noaa-global-hourly-pds.s3.amazonaws.com/$y/*.csv', NOSIGN, 'CSVWithNames', '$SCHEMA')
    WHERE toFloat64OrNull(LATITUDE) IS NOT NULL AND toFloat64OrNull(LONGITUDE) IS NOT NULL AND toFloat64OrNull(LATITUDE) BETWEEN -90 AND 90 AND toFloat64OrNull(LONGITUDE) BETWEEN -180 AND 180
    SETTINGS max_threads = 32, max_insert_threads = 16, input_format_allow_errors_ratio = 0.1, schema_inference_make_columns_nullable = 0, input_format_skip_unknown_fields = 1, max_insert_block_size = 4194304, min_insert_block_size_rows = 4194304, min_insert_block_size_bytes = 536870912"
    ch_query "ALTER TABLE \`$DB\`.isd REPLACE PARTITION $y FROM \`$DB\`.\`$s\`"; ch_query "DROP TABLE \`$DB\`.\`$s\`"
done
log "computing station climatology"
full_load isd_stations "SELECT station, lat, lon, name, t, ifNull(w, 0), ifNull(p, 0), obs FROM (
    SELECT station, avg(lat) AS lat, avg(lon) AS lon, any(name) AS name, avgIf(temperature, isNotNull(temperature)) AS t, avgIf(wind_speed, isNotNull(wind_speed)) AS w, avgIf(pressure, isNotNull(pressure)) AS p, count() AS obs
    FROM \`$DB\`.isd GROUP BY station) WHERE isNotNull(t) AND abs(lat) > 0.01 AND abs(lon) > 0.01 SETTINGS max_threads = 48"
log "done: $(table_rows isd) observations, $(table_rows isd_stations) stations"
