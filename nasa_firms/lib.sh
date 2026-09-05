FIRMS="https://firms.modaps.eosdis.nasa.gov/data/country/viirs-snpp"
FIRMS_COUNTRIES=(Brazil United_States Australia Russia Canada China India Indonesia Democratic_Republic_of_the_Congo Angola Zambia Mozambique Tanzania Argentina Bolivia Paraguay Mexico Colombia Venezuela Peru South_Africa Sudan South_Sudan Central_African_Republic Chad Nigeria Cameroon Ethiopia Kenya Madagascar Myanmar Thailand Laos Cambodia Vietnam Kazakhstan Mongolia Ukraine Spain Portugal France Italy Greece Turkey Algeria Morocco Iran Afghanistan Pakistan Chile Guinea Mali Burkina_Faso Ghana Zimbabwe Botswana Namibia Malawi Uganda Somalia Nepal Philippines Malaysia Papua_New_Guinea New_Zealand Uruguay Ecuador Guatemala Honduras Nicaragua Cuba Japan Germany Poland Sweden Finland Romania Serbia Syria Iraq Saudi_Arabia Yemen Egypt Libya Tunisia Senegal Benin Togo Niger Gabon Republic_of_the_Congo Sri_Lanka Bangladesh Uzbekistan Azerbaijan)
FIRMS_STRUCT='latitude Float64, longitude Float64, bright_ti4 Float32, scan Float32, track Float32, acq_date Date, acq_time String, satellite String, instrument String, confidence String, version String, bright_ti5 Float32, frp Float32, daynight String, type String'
# firms_load_year <year>: loads all countries of a year into the year's partition (countries without a file are skipped).
firms_load_year() {
    local y="$1" s c
    s="$(create_staging firms)"
    for c in "${FIRMS_COUNTRIES[@]}"; do
        ch_query "INSERT INTO \`$DB\`.\`$s\` (timestamp, acq_date, lat, lon, brightness, frp, confidence, daynight, satellite, country)
            SELECT parseDateTimeBestEffortOrZero(toString(acq_date) || ' ' || leftPad(acq_time, 4, '0')) AS timestamp, acq_date, latitude, longitude, bright_ti4, frp, confidence, daynight, satellite, '$c'
            FROM url('$FIRMS/$y/viirs-snpp_${y}_$c.csv', 'CSVWithNames', '$FIRMS_STRUCT')
            WHERE latitude BETWEEN -85.0511 AND 85.0511 AND longitude BETWEEN -180 AND 180
            SETTINGS max_threads = 8, max_http_get_redirects = 5" 2>/dev/null || true
    done
    ch_query "ALTER TABLE \`$DB\`.firms REPLACE PARTITION $y FROM \`$DB\`.\`$s\`"; ch_query "DROP TABLE \`$DB\`.\`$s\`"
    log "year $y: $(ch_query "SELECT count() FROM \`$DB\`.firms WHERE toYear(acq_date) = $y") detections"
}
