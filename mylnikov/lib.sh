# The Mylnikov Geo-Location API's public dumps: the Wi-Fi and mobile-cell position databases behind
# https://www.mylnikov.org/download, as psql COPY output with a header row.
#
# Both files are mirrored into the bucket's raw/ prefix, which most datasets here do not bother with.
# These are worth it: the dumps stopped in December 2019 and they are served from a personal site, so
# the mirror is the difference between the dataset being reproducible and not.
MYLNIKOV_BASE="https://mylnikov.org/dump2019"
MYLNIKOV_DUMP="2019-12-22"

# mylnikov_load_wifi <table>
mylnikov_load_wifi() {
    local t="$1"
    cd "$WORK_DIR"
    fetch_raw "$MYLNIKOV_BASE/wifi.csv" wifi.csv "$(r2_raw_prefix "$MYLNIKOV_DUMP/wifi.csv")"
    # Read as text and cast, rather than letting the CSV reader infer: a 2.3 GB file gets one chance
    # at inference from its first rows, and an id column of digits inferred as Float64 is how this
    # goes wrong (it has, on other datasets here).
    ch_insert_local "$t" "
        SELECT
            toUInt64OrZero(id) AS id,
            upper(bssid) AS bssid,
            toFloat64OrZero(lat) AS lat,
            toFloat64OrZero(lon) AS lon,
            toDateTime(toUInt32OrZero(updated)) AS updated,
            toUInt8OrZero(data) AS data
        FROM file('wifi.csv', CSVWithNames,
            'id String, bssid String, lat String, lon String, updated String, data String')
        WHERE lat BETWEEN -90 AND 90 AND lon BETWEEN -180 AND 180
          AND NOT (lat = 0 AND lon = 0)" --input_format_csv_empty_as_default 1
    rm -f wifi.csv
}

# mylnikov_load_cells <table>
mylnikov_load_cells() {
    local t="$1"
    cd "$WORK_DIR"
    fetch_raw "$MYLNIKOV_BASE/cell.csv" cell.csv "$(r2_raw_prefix "$MYLNIKOV_DUMP/cell.csv")"
    ch_insert_local "$t" "
        SELECT
            toUInt64OrZero(id) AS id,
            toInt16OrZero(data_source) AS data_source,
            radio_type,
            toUInt16OrZero(mcc) AS mcc,
            toUInt16OrZero(mnc) AS mnc,
            toUInt32OrZero(lac) AS lac,
            toUInt64OrZero(cellid) AS cellid,
            toFloat64OrZero(lat) AS lat,
            toFloat64OrZero(lon) AS lon,
            toUInt32OrZero(\`range\`) AS \`range\`,
            toDateTime(toUInt32OrZero(created)) AS created,
            toDateTime(toUInt32OrZero(updated)) AS updated
        FROM file('cell.csv', CSVWithNames,
            'id String, data_source String, radio_type String, mcc String, mnc String, lac String,
             cellid String, lat String, lon String, \`range\` String, created String, updated String')
        WHERE lat BETWEEN -90 AND 90 AND lon BETWEEN -180 AND 180
          AND NOT (lat = 0 AND lon = 0)" --input_format_csv_empty_as_default 1
    rm -f cell.csv
}
