GHCNH="https://www.ncei.noaa.gov/oa/global-historical-climatology-network/hourly"
GHCNH_STRUCT='STATION String, Station_name String, DATE DateTime64(0), LATITUDE Float64, LONGITUDE Float64, ELEVATION Nullable(Float64), temperature Nullable(Float64), dew_point_temperature Nullable(Float64), station_level_pressure Nullable(Float64), sea_level_pressure Nullable(Float64), wind_direction Nullable(Float64), wind_speed Nullable(Float64), wind_gust Nullable(Float64), precipitation Nullable(Float64), relative_humidity Nullable(Float64), wet_bulb_temperature Nullable(Float64), snow_depth Nullable(Float64), visibility Nullable(Float64), ceiling_height Nullable(Float64), pressure_3hr_change Nullable(Float64), sky_cover_summation_1 String, sky_cover_summation_2 String, sky_cover_summation_3 String, sky_cover_summation_4 String, pres_wx_MW1 String'
GHCNH_BATCH=400
ghcnh_station_ids() {
    [ -s stations.txt ] && [ "$(find stations.txt -mtime -7)" ] || ch_query "SELECT GHCN_ID FROM url('$GHCNH/doc/ghcnh-station-list.csv', 'CSVWithNames') WHERE GHCN_ID != '' ORDER BY GHCN_ID FORMAT TSV" > stations.txt
}
# ghcnh_load_year <year>: builds the year in staging from per-station files (url() brace lists skip 404s) and appends it.
# ReplacingMergeTree keyed by (location, timestamp, station): reloading a year supersedes its rows.
ghcnh_load_year() {
    local y="$1" s ids
    ghcnh_station_ids
    s="$(create_staging ghcnh)"
    mapfile -t all < stations.txt
    for ((i = 0; i < ${#all[@]}; i += GHCNH_BATCH)); do
        ids="$(printf '%s,' "${all[@]:i:GHCNH_BATCH}")"; ids="${ids%,}"
        ch_query "INSERT INTO \`$DB\`.\`$s\`
            SELECT DATE, LATITUDE, LONGITUDE, STATION, Station_name, ELEVATION, temperature, dew_point_temperature, sea_level_pressure, station_level_pressure,
                   CAST(wind_direction AS Nullable(Int16)), wind_speed, wind_gust, visibility, CAST(ceiling_height AS Nullable(Int32)),
                   if(sky_cover_summation_1 = '' AND sky_cover_summation_2 = '' AND sky_cover_summation_3 = '' AND sky_cover_summation_4 = '', NULL,
                      greatest(toUInt8OrZero(extract(sky_cover_summation_1, ':(\\d+)')), toUInt8OrZero(extract(sky_cover_summation_2, ':(\\d+)')),
                               toUInt8OrZero(extract(sky_cover_summation_3, ':(\\d+)')), toUInt8OrZero(extract(sky_cover_summation_4, ':(\\d+)'))) / 8.0 * 100),
                   precipitation, snow_depth, relative_humidity, wet_bulb_temperature, pressure_3hr_change, pres_wx_MW1
            FROM url('$GHCNH/access/by-year/$y/psv/GHCNh_{$ids}_$y.psv', 'CSVWithNames', '$GHCNH_STRUCT')
            WHERE LATITUDE BETWEEN -90 AND 90 AND LONGITUDE BETWEEN -180 AND 180
            SETTINGS format_csv_delimiter = '|', input_format_skip_unknown_fields = 1, input_format_allow_errors_ratio = 0.05, http_skip_not_found_url_for_globs = 1,
                     http_make_head_request = 0, max_download_threads = 16, max_insert_threads = 4, max_http_get_redirects = 3" \
            || warn "batch at $i failed for $y"
    done
    append_from_staging ghcnh "$s"
    log "year $y: $(ch_query "SELECT count() FROM \`$DB\`.ghcnh WHERE toYear(timestamp) = $y") rows"
}
