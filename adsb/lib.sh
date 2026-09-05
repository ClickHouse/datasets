# Loads readsb "trace_full" JSON files (globe history format) into a staging table and moves them into planes.
TRACE_STRUCT="icao String, r String, t String, dbFlags Int32, noRegData Bool, ownOp String, year UInt16, timestamp Decimal64(3), desc String,
    trace Array(Tuple(Decimal64(3), Float64, Float64, String, Float32, Float32, UInt32, Int32,
        Tuple(alert Int64, alt_geom Int64, gva Int64, nac_p Int64, nac_v Int64, nic Int64, nic_baro Int64, rc Int64, sda Int64, sil Int64, sil_type String, spi Int64,
              track Float64, type String, version Int64, category String, emergency String, flight String, squawk String, baro_rate Int64, nav_altitude_fms Int64,
              nav_altitude_mcp Int64, nav_modes Array(String), nav_qnh Float64, geom_rate Int64, ias Int64, mach Float64, mag_heading Float64, oat Int64, roll Float64,
              tas Int64, tat Int64, true_heading Float64, wd Int64, ws Int64, track_rate Float64, nav_heading Float64),
        LowCardinality(String), Int32, Int32, Int32, Float32))"

# traces_select <file glob> <data_source>
traces_select() { cat <<SQL
WITH arrayJoin(trace) AS elem, elem.1 AS time_offset, elem.9 AS aircraft
SELECT
    CAST(timestamp + time_offset AS DateTime64(3)) AS time, time::Date AS date,
    icao, r, t, dbFlags, noRegData, ownOp, year, desc,
    elem.2 AS lat, elem.3 AS lon, toInt32OrZero(elem.4) AS altitude, elem.5 AS ground_speed, elem.6 AS track_degrees, elem.7 AS flags, elem.8 AS vertical_rate,
    aircraft.alert, aircraft.alt_geom, aircraft.gva, aircraft.nac_p, aircraft.nac_v, aircraft.nic, aircraft.nic_baro, aircraft.rc, aircraft.sda, aircraft.sil,
    aircraft.sil_type, aircraft.spi, aircraft.track, aircraft.type, aircraft.version, aircraft.category, aircraft.emergency, trimRight(aircraft.flight),
    aircraft.squawk, aircraft.baro_rate, aircraft.nav_altitude_fms, aircraft.nav_altitude_mcp, aircraft.nav_modes, aircraft.nav_qnh, aircraft.geom_rate,
    aircraft.ias, aircraft.mach, aircraft.mag_heading, aircraft.oat, aircraft.roll, aircraft.tas, aircraft.tat, aircraft.true_heading, aircraft.wd, aircraft.ws,
    aircraft.track_rate, aircraft.nav_heading,
    elem.10 AS source, elem.11 AS geometric_altitude, elem.12 AS geometric_vertical_rate, elem.13 AS indicated_airspeed, elem.14 AS roll_angle,
    '$2' AS data_source
FROM file('$1', JSONEachRow, '$TRACE_STRUCT', 'gz')
SQL
}

# load_traces <glob> <data_source> <label>: staging -> samples -> MOVE PARTITION into planes
load_traces() {
    local glob="$1" src="$2" label="$3" s
    s="$(create_staging planes)"
    log "$label: parsing traces"
    ch_insert_local "$s" "$(traces_select "$glob" "$src")" --engine_file_skip_empty_files 1 --input_format_allow_errors_ratio 0.01 --input_format_allow_errors_num 100000 --max_threads "$(nproc)"
    local n; n="$(table_rows "$s")"
    [ "$n" -gt 0 ] || { warn "$label: no rows parsed"; ch_query "DROP TABLE \`$DB\`.\`$s\`"; return 1; }
    ch_query "INSERT INTO \`$DB\`.planes_sample10 SELECT * FROM \`$DB\`.\`$s\` WHERE rand() % 10 = 0"
    ch_query "INSERT INTO \`$DB\`.planes_sample100 SELECT * FROM \`$DB\`.\`$s\` WHERE rand() % 100 = 0"
    for p in $(ch_query "SELECT DISTINCT partition_id FROM system.parts WHERE database = '$DB' AND table = '$s' AND active"); do
        ch_query "ALTER TABLE \`$DB\`.\`$s\` MOVE PARTITION ID '$p' TO TABLE \`$DB\`.planes"
    done
    ch_query "DROP TABLE \`$DB\`.\`$s\`"
    log "$label: $n rows loaded"
}

# adsblol_load_day <YYYY-MM-DD>: downloads the daily release from GitHub (split tar parts), mirrors it, loads it. Returns 2 if not published.
adsblol_load_day() {
    local d="$1" year name url found=0
    year="$(sql_scalar "toYear(toDate('$d'))")"
    name="v$(sql_scalar "formatDateTime(toDate('$d'), '%Y.%m.%d')")-planes-readsb-prod-0"
    rm -rf "$name" "$name".tar*
    for try_year in "$year" $((year + 1)); do
        for suffix in '' .a{a..z}; do
            url="https://github.com/adsblol/globe_history_${try_year}/releases/download/${name}/${name}.tar${suffix}"
            url_exists "$url" || { [ "$suffix" = '' ] && continue || break; }
            fetch "$url" "${name}.tar${suffix}"
            r2_upload "${name}.tar${suffix}" "$(r2_raw_prefix "adsblol/${name}.tar${suffix}")"
            found=1
        done
        [ "$found" = 0 ] || break
    done
    [ "$found" = 1 ] || return 2
    mkdir -p "$name" && cat "$name".tar* | tar -x -C "$name"
    rm -f "$name".tar*
    [ "$(du -bs "$name" | cut -f1)" -gt 1000000000 ] || { warn "$name is suspiciously small; skipping"; rm -rf "$name"; return 2; }
    load_traces "$name/*readsb*/traces/**/*.json" adsb.lol "adsb.lol $d"
    rm -rf "$name"
}

# adsbexchange_load_month <YYYY-MM-01>: the hires-traces sample of the first day of the month. Returns 2 if not available.
adsbexchange_load_month() {
    local m="$1" path
    path="$(sql_scalar "formatDateTime(toDate('$m'), '%Y/%m/%d')")"
    url_exists "https://samples.adsbexchange.com/hires-traces/$path/" || return 2
    rm -rf samples.adsbexchange.com
    wget -q --recursive --no-parent --no-clobber "https://samples.adsbexchange.com/hires-traces/$path/" || true
    [ -d "samples.adsbexchange.com/hires-traces/$path" ] || return 2
    r2_upload_dir "samples.adsbexchange.com/hires-traces/$path" "$(r2_raw_prefix "adsbexchange/hires-traces/$path")"
    load_traces "samples.adsbexchange.com/hires-traces/$path/**/*.json" adsbexchange "adsbexchange $m"
    rm -rf samples.adsbexchange.com
}
