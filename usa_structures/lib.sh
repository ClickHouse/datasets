# USA Structures - ORNL/FEMA building footprints, from the Source Cooperative mirror.
#
# https://source.coop/wherobots/usa-structures  -  CC BY 4.0 / US government work.
#
# A file is the unit. The mirror holds the whole country as eleven GeoParquet parts of about
# 1.7 GB each; the other two directories are a 84 GB pmtiles pyramid and an Iceberg copy of the
# same rows, neither of which is what a table wants. Each part is loaded, counted against the
# rows the file says it has, and recorded - so a run that dies half way resumes at the part it
# reached rather than reloading 125 million buildings.
USAS_MIRROR="${USAS_MIRROR:-https://data.source.coop/wherobots/usa-structures/geoparquet}"
USAS_MIRROR_S3="${USAS_MIRROR_S3:-s3://us-west-2.opendata.source.coop/wherobots/usa-structures/geoparquet}"

# usas_files - the GeoParquet parts, in a stable order.
usas_files() {
    aws s3 ls --no-sign-request "$USAS_MIRROR_S3/" 2>/dev/null \
        | awk '{print $4}' | grep -E '\.parquet$' | sort
}

# usas_loaded <file> - 1 if this part is already recorded as loaded.
usas_loaded() {
    [ -f "$STATE_DIR/parts/$1" ]
}

# usas_load_file <file>
#
# The geometry column is left to inference here, unlike the other loaders in this collection,
# because inference is what gets it right: the files carry GeoParquet metadata and ClickHouse
# returns a MultiPolygon, which is exactly the type the table holds. Declaring it String would
# hand back WKB that still had to be parsed.
usas_load_file() {
    local f="$1" qid rows source_rows
    qid="usas-$(printf '%s' "$f" | tr -c 'a-zA-Z0-9' '-' | cut -c1-40)-$(date -u +%s%N)"

    source_rows="$(ch_query "SELECT count() FROM s3('$USAS_MIRROR/$f', NOSIGN, 'Parquet')" 2>/dev/null)"
    [ "${source_rows:-0}" -gt 0 ] || { warn "$f: the file reports no rows"; return 1; }

    if ! ch_query "INSERT INTO \`$DB\`.usa_structures
            (uuid, build_id, occupancy, primary_occupancy, secondary_occupancy, outbuilding,
             address, city, state, zip, fips, census_block, height, area_m2, area_sqft,
             elev_high, elev_low, source, validation_method, image_name, image_date, prod_date,
             usng, remarks, lat, lon, footprint)
          SELECT ifNull(UUID, '') AS uuid, BUILD_ID AS build_id,
                 ifNull(OCC_CLS, '') AS occupancy, ifNull(PRIM_OCC, '') AS primary_occupancy,
                 ifNull(SEC_OCC, '') AS secondary_occupancy, ifNull(OUTBLDG, '') AS outbuilding,
                 ifNull(PROP_ADDR, '') AS address, ifNull(PROP_CITY, '') AS city,
                 ifNull(PROP_ST, '') AS state, ifNull(PROP_ZIP, '') AS zip,
                 ifNull(FIPS, '') AS fips, ifNull(CENSUSCODE, '') AS census_block,
                 HEIGHT AS height, SQMETERS AS area_m2, SQFEET AS area_sqft,
                 H_ADJ_ELEV AS elev_high, L_ADJ_ELEV AS elev_low,
                 ifNull(SOURCE, '') AS source, ifNull(VAL_METHOD, '') AS validation_method,
                 ifNull(IMAGE_NAME, '') AS image_name, toDate(IMAGE_DATE) AS image_date,
                 toDate(PROD_DATE) AS prod_date,
                 ifNull(USNG, '') AS usng, ifNull(REMARKS, '') AS remarks,
                 LATITUDE AS lat, LONGITUDE AS lon, geometry AS footprint
          FROM s3('$USAS_MIRROR/$f', NOSIGN, 'Parquet')
          WHERE LATITUDE IS NOT NULL AND LONGITUDE IS NOT NULL
            AND abs(LATITUDE) <= 90 AND abs(LONGITUDE) <= 180" \
          --query_id "$qid" --max_insert_threads 4 --max_memory_usage 60000000000; then
        warn "$f: the insert failed"
        drop_parts_of usa_structures "$qid"
        return 1
    fi

    rows="$(inserted_rows "$qid")"
    # A few records carry no position at all and the WHERE drops them; anything more than a
    # handful means the file is not what it was taken for.
    if [ "${rows:-0}" -lt $(( source_rows * 99 / 100 )) ]; then
        warn "$f: holds $source_rows buildings but only $rows arrived; undoing"
        drop_parts_of usa_structures "$qid"
        return 1
    fi
    mkdir -p "$STATE_DIR/parts"
    printf '%s %s\n' "$rows" "$source_rows" > "$STATE_DIR/parts/$f"
    log "$f: $(printf "%'d" "$rows") buildings of $(printf "%'d" "$source_rows")"
}
