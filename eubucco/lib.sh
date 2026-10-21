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
# THE GEOMETRY IS READ AS RAW BYTES AND DECODED PER ROW. This is the part that matters.
# Italy's file mixes Polygon and MultiPolygon in one column; GeoParquet types that as the
# catch-all `Geometry`, and ClickHouse then reads it as neither:
#
#   Code: 53. CAST AS Array can only be performed between same-dimensional array types
#
# Declaring `Polygon` fails on the multipolygons, declaring `MultiPolygon` fails on the
# polygons, casting the variant fails, and accurateCastOrNull refuses the type outright. The
# reader materialises the whole column before any WHERE can exclude the offenders, so there is
# no filtering the problem away - 1,002 rows of Italy's 20,674,153 make the other twenty
# million unreadable, and the H3 tree is no escape because its files are cut by hexagon rather
# than country.
#
# Reading the column as `String` always works, whatever it holds, because WKB is just bytes.
# The fifth byte onward is a little-endian type code - 3 for a polygon, 6 for a multipolygon -
# and readWKBPolygon / readWKBMultiPolygon turn the bytes into shapes one row at a time. So
# every country goes through the same path, and a file may hold any mixture of the two.
EUBUCCO_MIRROR="${EUBUCCO_MIRROR:-https://data.source.coop/abry-tudelft/eubucco/parquet/country}"
EUBUCCO_MIRROR_S3="${EUBUCCO_MIRROR_S3:-s3://us-west-2.opendata.source.coop/abry-tudelft/eubucco/parquet/country}"

# The geometry is a String here on purpose; see above.
EUBUCCO_STRUCTURE="id Nullable(String), height Nullable(Float64), age Nullable(Float64),
    type Nullable(String), id_source Nullable(String), type_source Nullable(String), geometry String"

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

# eubucco_load_country <ISO3>
#
# AREA IS CARTESIAN AND SCALED BY LATITUDE, the same approximation microsoft_buildings uses:
# the ring's area in square degrees times the length of a degree of longitude at this latitude.
# Equirectangular, which at the size of a building is accurate to far better than the tracing
# error, and it avoids reprojecting 200 million polygons to measure them. It is taken over the
# outer ring of the first part, so a building in several pieces is measured by its largest.
#
# The centre is the midpoint of that ring's bounding box rather than a true centroid - it only
# has to order the table spatially, and for a building the two differ by metres.
eubucco_load_country() {
    local c="$1" qid rows source_rows
    qid="eubucco-$c-$(date -u +%s%N)"

    source_rows="$(ch_query "SELECT count() FROM s3('$EUBUCCO_MIRROR/$c.parquet', NOSIGN, 'Parquet', '$EUBUCCO_STRUCTURE')" 2>/dev/null)"
    [ "${source_rows:-0}" -gt 0 ] || { warn "$c: the file reports no buildings"; return 1; }

    if ! ch_query "INSERT INTO \`$DB\`.eubucco
            (country, id, id_source, height, construction_year, type, type_source, area_m2, lat, lon, footprint)
          SELECT country, id, id_source, height, construction_year, type, type_source,
                 toFloat32(abs(polygonAreaCartesian([ring])) * pow(111320.0, 2) * cos(lat * pi() / 180)) AS area_m2,
                 lat, lon, footprint
          FROM (
            WITH wkb(readWKTPolygon('POLYGON((0 0,1 0,1 1,0 0))')) AS safe_poly,
                 wkb(readWKTMultiPolygon('MULTIPOLYGON(((0 0,1 0,1 1,0 0)))')) AS safe_mp
            SELECT '$c' AS country,
                   ifNull(id, '') AS id,
                   ifNull(id_source, '') AS id_source,
                   toFloat32(height) AS height,
                   if(age IS NULL OR age < -32768 OR age > 32767, NULL, toInt16(age)) AS construction_year,
                   ifNull(type, '') AS type,
                   ifNull(type_source, '') AS type_source,
                   reinterpretAsUInt32(substring(geometry, 2, 4)) AS wkb_type,
                   -- 3 is a WKB polygon, 6 a multipolygon; a polygon becomes a one-part
                   -- multipolygon so every row has the same shape.
                   --
                   -- EACH READER IS FED A SHAPE IT CAN READ, which is why the condition
                   -- appears twice. if() is not short-circuit: both branches are evaluated
                   -- for every row, so readWKBMultiPolygon sees the polygons too and stops
                   -- the query with: expected geometry type MultiPolygon, got variant index 3.
                   -- Substituting a trivial valid shape for the rows the branch will discard
                   -- keeps both readers happy and leaves one pass over the file instead of
                   -- two, which on 106 GB is worth the awkwardness.
                   if(wkb_type = 6,
                      readWKBMultiPolygon(if(wkb_type = 6, geometry, safe_mp)),
                      [readWKBPolygon(if(wkb_type = 3, geometry, safe_poly))]) AS footprint,
                   footprint[1][1] AS ring,
                   (arrayMin(arrayMap(p -> p.2, ring)) + arrayMax(arrayMap(p -> p.2, ring))) / 2 AS lat,
                   (arrayMin(arrayMap(p -> p.1, ring)) + arrayMax(arrayMap(p -> p.1, ring))) / 2 AS lon
            FROM s3('$EUBUCCO_MIRROR/$c.parquet', NOSIGN, 'Parquet', '$EUBUCCO_STRUCTURE')
            WHERE length(geometry) > 5
              AND reinterpretAsUInt32(substring(geometry, 2, 4)) IN (3, 6)
          )
          WHERE length(ring) >= 4" \
          --query_id "$qid" --max_insert_threads 4 --max_memory_usage 60000000000; then
        warn "$c: the insert failed"
        drop_parts_of eubucco "$qid"
        return 1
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
