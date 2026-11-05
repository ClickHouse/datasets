# Shared by populate and update: (re)loads one year of GHCN-D from the NOAA bucket through a staging table.
# The table is a ReplacingMergeTree keyed by (station_id, date): reloading a year supersedes its rows.
NOAA_BUCKET="https://noaa-ghcn-pds.s3.amazonaws.com"

load_stations() {
    # Every field is read as a string and trimmed, including the numbers. ghcnd-stations.txt is
    # fixed-width and right-aligns its numeric columns, so the capture for latitude is " 17.1167"
    # with a leading space. Declaring it Float64 fails on the first row:
    #     Code: 72. Cannot read floating point value here:  17.1167 (at row 1)
    full_load noaa_stations "
        SELECT trim(id) AS id, toFloat64(trim(lat)) AS lat, toFloat64(trim(lon)) AS lon,
               toFloat32OrZero(trim(elevation)) AS elevation,
               trim(state) AS state, trim(name) AS name, trim(gsn) AS gsn_flag, trim(hcn) AS hcn_crn_flag, trim(wmo) AS wmo_id
        FROM url('$NOAA_BUCKET/ghcnd-stations.txt', Regexp,
            'id String, lat String, lon String, elevation String, state String, name String, gsn String, hcn String, wmo String')
        SETTINGS format_regexp = '^(.{11}) ?(.{8}) ?(.{9}) ?(.{6}) (.{2}) (.{30}) (.{3}) (.{3}) ?(.{0,5}).*\$', format_regexp_skip_unmatched = 1"
}

# load_year <year>: builds the year in a staging table and appends it atomically.
load_year() {
    local y="$1" s
    s="$(create_staging noaa)"
    ch_query "INSERT INTO \`$DB\`.\`$s\`
        WITH stations AS (SELECT id, location, elevation, name FROM \`$DB\`.noaa_stations)
        SELECT station_id, date, tempAvg, tempMax, tempMin, precipitation, snowfall, snowDepth, percentDailySun, averageWindSpeed, maxWindSpeed, weatherType,
               stations.location, stations.elevation, stations.name
        FROM
        (
            SELECT station_id, toDate32(parseDateTimeBestEffort(date)) AS date,
                anyIf(value, measurement = 'TAVG') AS tempAvg,
                anyIf(value, measurement = 'TMAX') AS tempMax,
                anyIf(value, measurement = 'TMIN') AS tempMin,
                anyIf(value, measurement = 'PRCP') AS precipitation,
                anyIf(value, measurement = 'SNOW') AS snowfall,
                anyIf(value, measurement = 'SNWD') AS snowDepth,
                anyIf(value, measurement = 'PSUN') AS percentDailySun,
                anyIf(value, measurement = 'AWND') AS averageWindSpeed,
                anyIf(value, measurement = 'WSFG') AS maxWindSpeed,
                toUInt8OrZero(replaceOne(anyIf(measurement, startsWith(measurement, 'WT') AND value = 1), 'WT', '')) AS weatherType
            FROM s3('$NOAA_BUCKET/csv.gz/$y.csv.gz', NOSIGN, CSV,
                'station_id String, date String, measurement String, value Int64, mFlag String, qFlag String, sFlag String, obsTime String')
            WHERE qFlag = '' AND (measurement IN ('PRCP', 'SNOW', 'SNWD', 'TMAX', 'TAVG', 'TMIN', 'PSUN', 'AWND', 'WSFG') OR startsWith(measurement, 'WT'))
            GROUP BY station_id, date
        ) AS noaa
        LEFT JOIN stations ON noaa.station_id = stations.id
        SETTINGS max_insert_threads = 8, join_use_nulls = 0"
    append_from_staging noaa "$s"
}
