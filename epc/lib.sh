# Energy Performance Certificates for England and Wales, from the Source Cooperative mirror.
#
# https://source.coop/addresscloud/epc  -  Open Government Licence v3.0.
#
# The mirror is a five-column extract of a register that has eighty-odd. Addresscloud published
# UPRN, the two ratings, the authority and a point; floor area, construction age, heating type,
# CO2 and - the one that hurts - the lodgement date are not there. The full register is at
# epc.opendatacommunities.org behind a click-through registration, which is why this is what
# the dataset loads.
EPC_MIRROR="${EPC_MIRROR:-https://data.source.coop/addresscloud/epc/geoparquet-local-authority}"
EPC_MIRROR_S3="${EPC_MIRROR_S3:-s3://us-west-2.opendata.source.coop/addresscloud/epc/geoparquet-local-authority}"

# epc_rebuild - the whole register, through a staging table.
#
# The structure is declared so `geometry` arrives as WKB rather than a parsed Point: the two
# coordinates this table wants come out of it with wkbPoint-style offsets, and reading the
# bytes directly avoids depending on how a given ClickHouse version renders GeoParquet.
# Little-endian WKB for a point is 1 byte order + 4 type + 8 x + 8 y, so x is bytes 6..13 and
# y is 14..21, reinterpreted as Float64.
epc_rebuild() {
    local s
    s="$(create_staging epc)"
    ch_query "INSERT INTO \`$DB\`.\`$s\` (uprn, local_authority, local_authority_name, current_rating, potential_rating, lat, lon)
        SELECT ifNull(UPRN, '') AS uprn,
               ifNull(LOCAL_AUTHORITY, '') AS local_authority,
               ifNull(LOCAL_AUTHORITY_LABEL, '') AS local_authority_name,
               ifNull(CURRENT_ENERGY_RATING, '') AS current_rating,
               ifNull(POTENTIAL_ENERGY_RATING, '') AS potential_rating,
               reinterpretAsFloat64(substring(geometry, 14, 8)) AS lat,
               reinterpretAsFloat64(substring(geometry, 6, 8)) AS lon
        FROM s3('$EPC_MIRROR/*.parquet', NOSIGN, 'Parquet',
                'UPRN Nullable(String), LOCAL_AUTHORITY Nullable(String), LOCAL_AUTHORITY_LABEL Nullable(String),
                 CURRENT_ENERGY_RATING Nullable(String), POTENTIAL_ENERGY_RATING Nullable(String), geometry String')
        WHERE length(geometry) >= 21" \
        --max_insert_threads 4 --max_memory_usage 30000000000 \
        || { ch_query "DROP TABLE IF EXISTS \`$DB\`.\`$s\`"; die "the insert failed"; }

    local rows bad
    rows="$(ch_query "SELECT count() FROM \`$DB\`.\`$s\`")"
    [ "${rows:-0}" -gt 10000000 ] \
        || { ch_query "DROP TABLE IF EXISTS \`$DB\`.\`$s\`"; die "only $(printf "%'d" "${rows:-0}") certificates parsed; not replacing the table"; }

    # The WKB offsets above are the whole risk in this loader: get them wrong and every
    # coordinate is garbage in a way no row count would show. England and Wales sit between
    # 49.8 and 55.9 north and 6.5 west to 1.9 east, so anything outside says the parse is wrong.
    bad="$(ch_query "SELECT countIf(lat < 49 OR lat > 56 OR lon < -8 OR lon > 3) FROM \`$DB\`.\`$s\`")"
    if [ "${bad:-0}" -gt $(( rows / 1000 )) ]; then
        ch_query "DROP TABLE IF EXISTS \`$DB\`.\`$s\`"
        die "$(printf "%'d" "$bad") of $(printf "%'d" "$rows") certificates fall outside England and Wales; the geometry parse is wrong"
    fi
    replace_from_staging epc "$s"
}
