# Shared by populate and update: (re)loads one year of GHCN-D from the NOAA bucket through a staging table.
# The table is a ReplacingMergeTree keyed by (station_id, date): reloading a year supersedes its rows.
#
# The year files come from `csv/by_year/`, which is the live prefix. The loader used to read
# `csv.gz/<year>.csv.gz`, and NOAA stopped writing that prefix in September 2022: its newest
# object is a partial 2022 and everything after it 404s. Every run since has failed with
#
#   Code: 499. Failed to get object info for key csv.gz/2026.csv.gz ... HTTP response code: 404
#
# which is why this table held 1970-2022 and 594 million rows against a README promising 1.1
# billion. `csv/by_year/` is updated daily, is uncompressed, has a header row, and goes back to
# 1750 rather than 1900. Parquet exists too, under parquet/by_year/YEAR=.../, and would be
# faster to read; CSV is kept because the column handling above is written against it and the
# bottleneck is the aggregation rather than the parse.
NOAA_BUCKET="https://noaa-ghcn-pds.s3.amazonaws.com"

# noaa_years: the years csv/by_year/ actually holds, oldest first. Not a range - 1750 is there
# and 1751 to 1762 are not.
noaa_years() {
    aws s3 ls --no-sign-request s3://noaa-ghcn-pds/csv/by_year/ \
        | awk '{print $NF}' | grep -oE '^[0-9]{4}\.csv$' | cut -d. -f1 | sort -n
}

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

# load_ski_resorts: the list of US resorts that queries/02 joins with the stations. It never changes: the
# address names a revision. The source has a few resorts in the wrong place (Hogadon, Wyoming is put at
# Reno, Nevada, and would get the snow of another resort), so the coordinates are kept only if there is a
# station of the same state within 50 km. The state code is the end of the name, except for Plattekill
# Mountain, New York. Needs noaa_stations.
SKI_RESORTS_URL="https://gist.githubusercontent.com/gingerwizard/dd022f754fd128fdaf270e58fa052e35/raw/622e03c37460f17ef72907afe554cb1c07f91f23/ski_resort_stats.csv"
load_ski_resorts() {
    full_load noaa_ski_resorts "
        WITH located AS
        (
            SELECT r.resort_name AS resort_name
            FROM url('$SKI_RESORTS_URL', CSVWithNames) AS r
            INNER JOIN \`$DB\`.noaa_stations AS s ON s.state = if(r.state = 'New York', 'NY', right(trim(r.resort_name), 2))
            WHERE startsWith(s.id, 'US') AND r.lat IS NOT NULL AND r.lon IS NOT NULL
              AND geoDistance(s.lon, s.lat, assumeNotNull(r.lon), assumeNotNull(r.lat)) < 50000
        )
        SELECT trim(resort_name) AS resort_name, state, summit, base, vertical, lifts, runs, acres,
               green_percent, green_acres, blue_percent, blue_acres, black_percent, black_acres,
               if(r.resort_name IN (SELECT resort_name FROM located), r.lat, NULL) AS lat,
               if(r.resort_name IN (SELECT resort_name FROM located), r.lon, NULL) AS lon
        FROM url('$SKI_RESORTS_URL', CSVWithNames) AS r"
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
            -- The date is eight digits, YYYYMMDD, and it is cut apart rather than parsed.
            -- parseDateTimeBestEffort returns a DateTime, whose epoch is 1970, so every
            -- observation before then came back as 1970-01-01 - which is why this table held
            -- nothing older than 1970 while the source goes back to 1750. Date32 reaches 1750
            -- and the three substrings are also faster than the best-effort parser.
            SELECT station_id,
                   toDate32(concat(substring(date, 1, 4), '-', substring(date, 5, 2), '-', substring(date, 7, 2))) AS date,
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
            FROM s3('$NOAA_BUCKET/csv/by_year/$y.csv', NOSIGN, CSV,
                'station_id String, date String, measurement String, value Int64, mFlag String, qFlag String, sFlag String, obsTime String')
            WHERE qFlag = '' AND (measurement IN ('PRCP', 'SNOW', 'SNWD', 'TMAX', 'TAVG', 'TMIN', 'PSUN', 'AWND', 'WSFG') OR startsWith(measurement, 'WT'))
            GROUP BY station_id, date
        ) AS noaa
        LEFT JOIN stations ON noaa.station_id = stations.id
        -- csv/by_year/ carries a header row; csv.gz/ did not. Positional CSV with the first
        -- line skipped, not CSVWithNames: the file's names are ID, DATE, ELEMENT, DATA_VALUE
        -- and a WithNames format would match those against the structure's station_id, date,
        -- measurement, value and find nothing.
        SETTINGS max_insert_threads = 8, join_use_nulls = 0, input_format_csv_skip_first_lines = 1"
    append_from_staging noaa "$s"
}
