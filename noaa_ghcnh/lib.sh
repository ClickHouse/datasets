GHCNH="https://www.ncei.noaa.gov/oa/global-historical-climatology-network/hourly"
# Every field String, converted explicitly below.
#
# The columns were typed Nullable(Float64) and `wind_direction` turned out to carry the literal
# `Null` - not empty, the four characters - in the Algerian stations of 1901 and plenty
# elsewhere. CSV has one null representation and that is not it, so the whole batch of 400
# stations died with `Cannot read floating point value here: Null|...`, which reads like a
# delimiter problem and is not one. `input_format_allow_errors_ratio = 0.05` does not save it
# either: in those files it is almost every row.
#
# There are 329 columns in a GHCNh file and 25 are named here; the rest are measurement,
# quality, report-type and source codes that CSVWithNames skips by name. Any of the 25 could
# acquire a `Null` the same way, so none of them is trusted to a numeric type at read time.
GHCNH_STRUCT='STATION String, Station_name String, DATE String, LATITUDE String, LONGITUDE String, ELEVATION String, temperature String, dew_point_temperature String, station_level_pressure String, sea_level_pressure String, wind_direction String, wind_speed String, wind_gust String, precipitation String, relative_humidity String, wet_bulb_temperature String, snow_depth String, visibility String, ceiling_height String, pressure_3hr_change String, sky_cover_summation_1 String, sky_cover_summation_2 String, sky_cover_summation_3 String, sky_cover_summation_4 String, pres_wx_MW1 String'
GHCNH_BATCH=400
ghcnh_station_ids() {
    [ -s stations.txt ] && [ "$(find stations.txt -mtime -7)" ] || ch_query "SELECT GHCN_ID FROM url('$GHCNH/doc/ghcnh-station-list.csv', 'CSVWithNames') WHERE GHCN_ID != '' ORDER BY GHCN_ID FORMAT TSV" > stations.txt
}
# ghcnh_load_year <year>: builds the year in staging from per-station files (url() brace lists skip 404s) and appends it.
# ReplacingMergeTree keyed by (location, timestamp, station): reloading a year supersedes its rows.
ghcnh_load_year() {
    local y="$1" s ids batches=0 failed=0
    ghcnh_station_ids
    s="$(create_staging ghcnh)"
    mapfile -t all < stations.txt
    for ((i = 0; i < ${#all[@]}; i += GHCNH_BATCH)); do
        ids="$(printf '%s,' "${all[@]:i:GHCNH_BATCH}")"; ids="${ids%,}"
        batches=$((batches + 1))
        # GHCNh writes its missing-data codes into the measurement columns and they survive the
        # cast: 999 and -999 for most fields, 9999 for the two pressures, which are the only
        # fields whose real values come anywhere near a thousand. Counted across 5,786,625,892
        # rows on 2026-11-15: 49,957,538 of them in visibility, 2,650,524 in relative humidity,
        # 429,428 in wind speed, 6,623 in temperature and 24 in pressure. A visibility of 999 km
        # and a temperature of 999 C are not readings, and nothing distinguishes them from one
        # afterwards except their own impossibility.
        ch_query "WITH (x -> if(abs(x) >= 999, NULL, x)) AS nos,
                       (x -> if(abs(x) >= 9999, NULL, x)) AS nos_pressure
            INSERT INTO \`$DB\`.\`$s\`
            SELECT ts, lat, lon, STATION, Station_name,
                   toFloat32OrNull(ELEVATION), nos(toFloat32OrNull(temperature)), nos(toFloat32OrNull(dew_point_temperature)),
                   nos_pressure(toFloat32OrNull(sea_level_pressure)), nos_pressure(toFloat32OrNull(station_level_pressure)),
                   toInt16OrNull(wind_direction), nos(toFloat32OrNull(wind_speed)), nos(toFloat32OrNull(wind_gust)),
                   nos(toFloat32OrNull(visibility)), toInt32OrNull(ceiling_height),
                   if(sky_cover_summation_1 = '' AND sky_cover_summation_2 = '' AND sky_cover_summation_3 = '' AND sky_cover_summation_4 = '', NULL,
                      greatest(toUInt8OrZero(extract(sky_cover_summation_1, ':(\\d+)')), toUInt8OrZero(extract(sky_cover_summation_2, ':(\\d+)')),
                               toUInt8OrZero(extract(sky_cover_summation_3, ':(\\d+)')), toUInt8OrZero(extract(sky_cover_summation_4, ':(\\d+)'))) / 8.0 * 100),
                   nos(toFloat32OrNull(precipitation)), nos(toFloat32OrNull(snow_depth)), nos(toFloat32OrNull(relative_humidity)),
                   nos(toFloat32OrNull(wet_bulb_temperature)), nos(toFloat32OrNull(pressure_3hr_change)), pres_wx_MW1
            FROM (SELECT *, toFloat64OrNull(LATITUDE) AS lat, toFloat64OrNull(LONGITUDE) AS lon,
                            -- 64, not the plain one: these records start in 1901 and DateTime
                            -- begins in 1970, so parseDateTimeBestEffort puts every one of
                            -- them on the epoch without complaining.
                            parseDateTime64BestEffortOrNull(DATE, 0) AS ts
                  FROM url('$GHCNH/access/by-year/$y/psv/GHCNh_{$ids}_$y.psv', 'CSVWithNames', '$GHCNH_STRUCT'))
            -- timestamp is not Nullable, and a row whose DATE will not parse must not land on
            -- the epoch: that is how noaa collapsed a third of its history onto 1970-01-01.
            WHERE ts IS NOT NULL AND lat BETWEEN -90 AND 90 AND lon BETWEEN -180 AND 180
            SETTINGS format_csv_delimiter = '|', input_format_skip_unknown_fields = 1, input_format_allow_errors_ratio = 0.05, http_skip_not_found_url_for_globs = 1,
                     http_make_head_request = 0, max_download_threads = 16, max_insert_threads = 4, max_http_get_redirects = 3" \
            || { warn "batch at $i failed for $y"; failed=$((failed + 1)); }
    done
    append_from_staging ghcnh "$s"
    local rows; rows="$(ch_query "SELECT count() FROM \`$DB\`.ghcnh WHERE toYear(timestamp) = $y")"
    ch_query "INSERT INTO \`$DB\`.ghcnh_years (year, batches, batches_failed, rows)
              VALUES ($y, $batches, $failed, ${rows:-0})" >/dev/null
    if [ "$failed" != 0 ]; then
        warn "year $y: $failed of $batches batches failed; the year is incomplete and will be loaded again"
        return 1
    fi
    log "year $y: $(printf "%'d" "${rows:-0}") rows"
}
