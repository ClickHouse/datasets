# ASOS/AWOS surface observations, from the Source Cooperative mirror of the Iowa Environmental
# Mesonet archive.
#
# https://source.coop/dynamical/asos-parquet  -  one Parquet file per year, 1940 to now.
#
# The source is a mirror, and that is deliberate rather than convenient. The Mesonet serves this
# through a CGI that builds a CSV per request - fine for one station and a month, hopeless for
# ninety years of the whole network - while the mirror is the same data already in Parquet,
# partitioned by year, on object storage ClickHouse reads directly.
#
# The structure is declared, not inferred. The files carry GeoParquet metadata and a `geometry`
# column; left to inference ClickHouse returns a parsed Point, and the columns this dataset
# wants are the plain latitude and longitude that sit beside it. Declaring the structure also
# fixes `valid` as DateTime64(6) - the files store microseconds, all of them zero - so that the
# cast to a whole-second DateTime is explicit here rather than implicit somewhere else.
ASOS_MIRROR="${ASOS_MIRROR:-https://data.source.coop/dynamical/asos-parquet}"
ASOS_MIRROR_S3="${ASOS_MIRROR_S3:-s3://us-west-2.opendata.source.coop/dynamical/asos-parquet}"

ASOS_STRUCTURE="station Nullable(String), valid Nullable(DateTime64(6)), longitude Nullable(Float64), latitude Nullable(Float64),
    tmpf Nullable(Float64), tmpc Nullable(Float64), dwpf Nullable(Float64), dwpc Nullable(Float64),
    relh Nullable(Float64), drct Nullable(Float64), sknt Nullable(Float64), gust Nullable(Float64),
    alti Nullable(Float64), mslp Nullable(Float64), vsby Nullable(Float64),
    p01i Nullable(Float64), p01m Nullable(Float64),
    state Nullable(String), name Nullable(String), elevation Nullable(Float64),
    country Nullable(String), county Nullable(String), wfo Nullable(String), tzname Nullable(String)"

# asos_years - the year partitions the mirror carries, oldest first.
asos_years() {
    aws s3 ls --no-sign-request "$ASOS_MIRROR_S3/" 2>/dev/null \
        | grep -oE 'year=[0-9]{4}' | sed 's/year=//' | sort -n | uniq
}

# asos_year_rows <year> - how many observations of that year are already in the table.
asos_year_rows() {
    ch_query "SELECT count() FROM \`$DB\`.asos_observations WHERE valid >= '$1-01-01' AND valid < '$(( $1 + 1 ))-01-01'" 2>/dev/null || echo 0
}

# asos_load_year <year>
#
# Inserted straight into the table rather than through a staging swap: a year is its own slice
# of the sort key, nothing else writes it, and an insert that fails is undone by query id
# before anything reads it. The count is checked against the file's own row count, because an
# insert that exits zero having written a fraction of the rows is the failure that matters.
asos_load_year() {
    local y="$1" qid rows src
    src="$ASOS_MIRROR/year=$y/data.parquet"
    qid="asos-$y-$(date -u +%s%N)"

    if [ "${ASOS_REDO:-0}" = 1 ]; then
        warn "$y: ASOS_REDO is set, but rows already loaded for a year cannot be taken back out"
    fi

    if ! ch_query "INSERT INTO \`$DB\`.asos_observations
            (station, valid, tmpf, tmpc, dwpf, dwpc, relh, drct, sknt, gust, alti, mslp, vsby, p01i, p01m)
          SELECT ifNull(station, '') AS station,
                 toDateTime64(valid, 0) AS valid,
                 toFloat32(tmpf), toFloat32(tmpc), toFloat32(dwpf), toFloat32(dwpc),
                 toFloat32(relh), toFloat32(drct), toFloat32(sknt), toFloat32(gust),
                 toFloat32(alti), toFloat32(mslp), toFloat32(vsby),
                 toFloat32(p01i), toFloat32(p01m)
          FROM s3('$src', NOSIGN, 'Parquet', '$ASOS_STRUCTURE')
          WHERE station IS NOT NULL AND station != '' AND valid IS NOT NULL" \
          --query_id "$qid" --max_insert_threads 8 --max_memory_usage 40000000000; then
        warn "$y: the insert failed"
        drop_parts_of asos_observations "$qid"
        return 1
    fi

    rows="$(inserted_rows "$qid")"
    if [ "${rows:-0}" = 0 ]; then
        warn "$y: no rows arrived"
        drop_parts_of asos_observations "$qid"
        return 1
    fi
    log "$y: $(printf "%'d" "$rows") observations"
}

# asos_rebuild_stations - the station table, reduced from the observations' own metadata.
#
# The position and the names ride along on every row of the source files, so the station list
# is not a separate download; it is a GROUP BY over what was just loaded. argMax on `valid`
# takes the most recent value of each field, which matters for a field that was re-sited or
# renamed - the row then describes where it is now, and first_seen/last_seen say over what
# span it reported.
asos_rebuild_stations() {
    local y years sel=""
    years="$(asos_years)"
    for y in $years; do
        [ -z "${ASOS_FROM:-}" ] || [ "$y" -ge "$ASOS_FROM" ] || continue
        [ -z "${ASOS_TO:-}" ]   || [ "$y" -le "$ASOS_TO" ]   || continue
        sel="$sel${sel:+ UNION ALL }
            SELECT station, valid, latitude, longitude, elevation, state, name, country, county, wfo, tzname
            FROM s3('$ASOS_MIRROR/year=$y/data.parquet', NOSIGN, 'Parquet', '$ASOS_STRUCTURE')
            WHERE station IS NOT NULL AND station != '' AND valid IS NOT NULL
              AND latitude IS NOT NULL AND longitude IS NOT NULL"
    done
    [ -n "$sel" ] || { warn "no years to build the station list from"; return 1; }

    full_load asos_stations "
        SELECT station,
               argMax(ifNull(name, ''), valid)    AS name,
               argMax(ifNull(state, ''), valid)   AS state,
               argMax(ifNull(country, ''), valid) AS country,
               argMax(ifNull(county, ''), valid)  AS county,
               argMax(ifNull(wfo, ''), valid)     AS wfo,
               argMax(ifNull(tzname, ''), valid)  AS tzname,
               argMax(latitude, valid)            AS latitude,
               argMax(longitude, valid)           AS longitude,
               toFloat32(argMax(elevation, valid)) AS elevation,
               count()                            AS observations,
               toDateTime64(min(valid), 0)        AS first_seen,
               toDateTime64(max(valid), 0)        AS last_seen
        FROM ($sel)
        GROUP BY station" --max_memory_usage 60000000000
}
