# EUBUCCO v0.1, from the Source Cooperative mirror.
#
# https://source.coop/abry-tudelft/eubucco  -  ODbL, inherited from OpenStreetMap.
#
# A COUNTRY IS THE UNIT. The mirror publishes the same buildings twice: `country/`, 27 files of
# 106 GB, and `h3/`, 3,198 files of 66 GB cut into H3 cells. The H3 tree is more granular and
# would load in smaller pieces, but it carries no country column, and the country is the
# dimension this data is actually about - attribute coverage varies by national cadastre, not
# by hexagon. So the country files are the source and the ISO code comes from the filename.
#
# THE STRUCTURE IS DECLARED, AND THIS IS NOT OPTIONAL HERE. `type` is a string in every file
# that has values and all-NULL in the files that do not - Cyprus, Luxembourg, the Netherlands -
# so inference reads it as Float64 in those and String elsewhere. Loading country by country
# with inference would therefore give a different schema per country and silently drop `type`
# wherever it guessed a number. Declaring it once fixes that.
EUBUCCO_MIRROR="${EUBUCCO_MIRROR:-https://data.source.coop/abry-tudelft/eubucco/parquet/country}"
EUBUCCO_MIRROR_S3="${EUBUCCO_MIRROR_S3:-s3://us-west-2.opendata.source.coop/abry-tudelft/eubucco/parquet/country}"
EUBUCCO_H3="${EUBUCCO_H3:-https://data.source.coop/abry-tudelft/eubucco/parquet/h3}"

EUBUCCO_STRUCTURE="id Nullable(String), height Nullable(Float64), age Nullable(Float64),
    type Nullable(String), id_source Nullable(String), type_source Nullable(String), geometry Polygon"

# eubucco_countries - the ISO3 codes the mirror carries, smallest file first so a run produces
# usable data in a minute rather than after Germany's 47 GB.
eubucco_countries() {
    aws s3 ls --no-sign-request "$EUBUCCO_MIRROR_S3/" 2>/dev/null \
        | awk '$4 ~ /\.parquet$/ {print $3, substr($4, 1, length($4) - 8)}' \
        | sort -n | awk '{print $2}'
}

# eubucco_rows <ISO3> - how many of that country are already in the table.
eubucco_rows() {
    ch_query "SELECT count() FROM \`$DB\`.eubucco WHERE country = '$1'" 2>/dev/null || echo 0
}

# eubucco_load_from_h3 <ISO3> - the same country, taken out of the H3 tree, cell by cell.
#
# ONE COUNTRY FILE CANNOT BE READ AT ALL, and it is Italy. Its `geometry` column mixes Polygon
# and MultiPolygon, so GeoParquet types it as the catch-all `Geometry`, and ClickHouse then
# reads it as neither:
#
#   Code: 53. CAST AS Array can only be performed between same-dimensional array types
#
# Declaring Polygon fails, declaring MultiPolygon fails, casting the variant fails, and
# accurateCastOrNull refuses the type outright. Reading the column as a raw WKB String does
# work, and says how lopsided this is: of Italy's 20,674,153 buildings, 20,673,151 are WKB
# polygons and 1,002 are multipolygons. A thousandth of a percent of the rows makes the other
# twenty million unreadable.
#
# So Italy comes from the mirror's H3 tree instead, ONE CELL AT A TIME. A cell that happens to
# contain one of those 1,002 fails and is skipped; the rest load. There is no country column in
# that tree, but every EUBUCCO id begins with its ISO code - 'v0.1-ITA.' - which is an exact
# filter needing no geometry test, and the cells holding a country are found by reading only
# the id column, which is cheap.
eubucco_load_from_h3() {
    local c="$1" cells cell qid rows total=0 skipped=0
    log "$c: the country file cannot be read; taking it from the H3 tree, cell by cell"

    cells="$(ch_query "SELECT DISTINCT splitByChar('/', _path)[-1]
                       FROM s3('$EUBUCCO_H3/**/*.parquet', NOSIGN, 'Parquet', 'id Nullable(String)')
                       WHERE startsWith(ifNull(id, ''), 'v0.1-$c.')
                       ORDER BY 1" 2>/dev/null)"
    [ -n "$cells" ] || { warn "$c: no H3 cell holds it"; return 1; }
    log "$c: in $(wc -l <<<"$cells") H3 cells"

    for cell in $cells; do
        qid="eubucco-h3-$c-${cell%%.*}-$(date -u +%s%N)"
        if ! ch_query "INSERT INTO \`$DB\`.eubucco
                (country, id, id_source, height, construction_year, type, type_source, area_m2, lat, lon, footprint)
              WITH geometry[1] AS ring
              SELECT '$c' AS country,
                     ifNull(id, '') AS id, ifNull(id_source, '') AS id_source,
                     toFloat32(height) AS height,
                     if(age IS NULL OR age < -32768 OR age > 32767, NULL, toInt16(age)) AS construction_year,
                     ifNull(type, '') AS type, ifNull(type_source, '') AS type_source,
                     toFloat32(abs(polygonAreaCartesian([ring])) * pow(111320.0, 2) * cos(lat * pi() / 180)) AS area_m2,
                     (arrayMin(arrayMap(p -> p.2, ring)) + arrayMax(arrayMap(p -> p.2, ring))) / 2 AS lat,
                     (arrayMin(arrayMap(p -> p.1, ring)) + arrayMax(arrayMap(p -> p.1, ring))) / 2 AS lon,
                     geometry AS footprint
              FROM s3('$EUBUCCO_H3/h3_cell=${cell%%.*}/$cell', NOSIGN, 'Parquet',
                      'id Nullable(String), height Nullable(Float64), age Nullable(Float64),
                       type Nullable(String), id_source Nullable(String), type_source Nullable(String), geometry Polygon')
              WHERE startsWith(ifNull(id, ''), 'v0.1-$c.')
                AND length(geometry) > 0 AND length(ring) >= 4" \
              --query_id "$qid" --max_memory_usage 40000000000 2>/dev/null; then
            drop_parts_of eubucco "$qid"
            skipped=$((skipped + 1))
            continue
        fi
        rows="$(inserted_rows "$qid")"
        total=$((total + ${rows:-0}))
    done

    [ "$total" -gt 0 ] || { warn "$c: the H3 tree yielded nothing"; return 1; }
    log "$c: $(printf "%'d" "$total") buildings from the H3 tree${skipped:+, $skipped cell(s) skipped for mixed geometry}"
}

# eubucco_load_country <ISO3>
#
# AREA IS CARTESIAN AND SCALED BY LATITUDE, the same approximation microsoft_buildings uses:
# the ring's area in square degrees times the length of a degree of longitude at this latitude.
# Equirectangular, which at the size of a building is accurate to far better than the tracing
# error, and it avoids reprojecting 200 million polygons to measure them.
#
# The centre is the midpoint of the outer ring's bounding box rather than a true centroid -
# it only has to order the table spatially, and for a building the two differ by metres.
eubucco_load_country() {
    local c="$1" qid rows source_rows
    qid="eubucco-$c-$(date -u +%s%N)"

    source_rows="$(ch_query "SELECT count() FROM s3('$EUBUCCO_MIRROR/$c.parquet', NOSIGN, 'Parquet', '$EUBUCCO_STRUCTURE')" 2>/dev/null)"
    [ "${source_rows:-0}" -gt 0 ] || { warn "$c: the file reports no buildings"; return 1; }

    if ! ch_query "INSERT INTO \`$DB\`.eubucco
            (country, id, id_source, height, construction_year, type, type_source, area_m2, lat, lon, footprint)
          WITH geometry[1] AS ring
          SELECT '$c' AS country,
                 ifNull(id, '') AS id,
                 ifNull(id_source, '') AS id_source,
                 toFloat32(height) AS height,
                 if(age IS NULL OR age < -32768 OR age > 32767, NULL, toInt16(age)) AS construction_year,
                 ifNull(type, '') AS type,
                 ifNull(type_source, '') AS type_source,
                 toFloat32(abs(polygonAreaCartesian([ring])) * pow(111320.0, 2) * cos(lat * pi() / 180)) AS area_m2,
                 (arrayMin(arrayMap(p -> p.2, ring)) + arrayMax(arrayMap(p -> p.2, ring))) / 2 AS lat,
                 (arrayMin(arrayMap(p -> p.1, ring)) + arrayMax(arrayMap(p -> p.1, ring))) / 2 AS lon,
                 geometry AS footprint
          FROM s3('$EUBUCCO_MIRROR/$c.parquet', NOSIGN, 'Parquet', '$EUBUCCO_STRUCTURE')
          WHERE length(geometry) > 0 AND length(ring) >= 4" \
          --query_id "$qid" --max_insert_threads 4 --max_memory_usage 60000000000; then
        warn "$c: the country file could not be loaded"
        drop_parts_of eubucco "$qid"
        eubucco_load_from_h3 "$c"
        return $?
    fi

    rows="$(inserted_rows "$qid")"
    # The WHERE only drops a building with no usable outline, and a file full of those is a
    # file that is not what it was taken for.
    if [ "${rows:-0}" -lt $(( source_rows * 99 / 100 )) ]; then
        warn "$c: the file holds $source_rows buildings but only $rows arrived; undoing"
        drop_parts_of eubucco "$qid"
        return 1
    fi
    log "$c: $(printf "%'d" "$rows") buildings of $(printf "%'d" "$source_rows")"
}
