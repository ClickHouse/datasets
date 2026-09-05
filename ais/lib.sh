MC="https://coast.noaa.gov/htdata/CMSP/AISDataHandler"
# ais_load_day <YYYY-MM-DD>: downloads the daily zip, mirrors it, inserts it. Returns 2 if not published.
ais_load_day() {
    local d="$1" y="${1:0:4}" f zip csv
    f="AIS_${d//-/_}"; zip="$f.zip"
    url_exists "$MC/$y/$zip" || return 2
    fetch "$MC/$y/$zip" "$zip"
    r2_upload "$zip" "$(r2_raw_prefix "marinecadastre/$y/$zip")"
    ch_insert_local ais_positions "
        SELECT parseDateTimeBestEffort(BaseDateTime) AS timestamp, LAT AS lat, LON AS lon, toUInt32(MMSI) AS mmsi, toFloat32(SOG) AS sog, toFloat32(COG) AS cog,
               toUInt16(least(greatest(ifNull(Heading, 511), 0), 65535)) AS heading, toUInt8(ifNull(toUInt8OrNull(Status), 15)) AS nav_status,
               VesselName AS vessel_name, IMO AS imo, CallSign AS call_sign, toUInt16OrZero(VesselType) AS vessel_type,
               toFloat32OrZero(Length) AS length, toFloat32OrZero(Width) AS width, toFloat32OrZero(Draft) AS draft, toUInt16OrZero(Cargo) AS cargo, substring(TransceiverClass, 1, 1) AS transceiver_class
        FROM file('$zip :: *.csv', CSVWithNames, 'MMSI Int64, BaseDateTime String, LAT Float64, LON Float64, SOG Float64, COG Float32, Heading Nullable(Float64), VesselName String, IMO String, CallSign String, VesselType String, Status String, Length String, Width String, Draft String, Cargo String, TransceiverClass String')
        WHERE LAT BETWEEN -85.0511 AND 85.0511 AND LON BETWEEN -180 AND 180 AND MMSI BETWEEN 0 AND 4294967295" \
        --input_format_skip_unknown_fields 1 --input_format_csv_empty_as_default 1
    rm -f "$zip"
}
