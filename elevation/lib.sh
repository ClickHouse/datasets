# Global bare-earth elevation, from the Mapzen/Tilezen Terrain Tiles mirror on AWS Open Data.
#
# https://registry.opendata.aws/terrain-tiles/  -  attribution required, see
# elevation/LICENSE-terrain-tiles.txt and https://github.com/tilezen/joerd/blob/master/docs/attribution.md
#
# 65,341 one-degree tiles, 189 GiB gzipped, laid out as skadi/<band>/<tile>.hgt.gz where band is
# 'N44' and tile is 'N44W072'. The grid is complete and exactly regular: 181 latitude bands of
# 361 tiles each, -90 to +90 and -180 to +180. No credentials.
#
# .hgt IS THE FRIENDLIEST RASTER FORMAT THERE IS: no header at all, just 3601 x 3601 big-endian
# signed 16-bit metres, row-major from the north-west corner. ClickHouse decompresses the .gz by
# extension and reinterpret() turns the whole blob into an Array(Int16) in one step; byteSwap()
# fixes the endianness element by element, which is one instruction per sample.
#
# THIS IS NOT PURE SRTM. Tilezen composites fourteen models - SRTM, GMTED2010, ArcticDEM, 3DEP,
# EU-DEM, CDEM, ETOPO1 bathymetry and several national ones - so there is data above 60 N where
# SRTM stops and the oceans carry depth rather than nothing. See elevation_tiles.sql.
#
# A LATITUDE BAND IS THE UNIT OF WORK. 360 tiles, about 1 GiB of download and 12,960 rows per
# band, 180 bands. One insert per band is enough work for the server to parallelise and small
# enough that an interrupted run loses at most a band; elevation_files records it tile by tile
# so a half-finished band is visible.
#
# THE SOURCE GRID IS 181 x 361 AND THE EARTH IS 180 x 360. .hgt tiles are named by their
# south-west corner and cover a whole degree inclusive of both edges, so the mirror indexes them
# from -90/-180 through +90/+180 - which gives one band and one column too many:
#
#   N90*  covers latitude 90 to 91, which is not a place;
#   *E180 covers longitude 180 to 181, which is the same ground as *W180 already covers.
#
# Both are skipped. Keeping them would put 19,512 squares off the planet and double-count the
# antimeridian, and the table's claim is that summing over it counts every point on Earth exactly
# once. (The two are not byte-identical in the source, so this is a choice between two renderings
# of the same ground, not the removal of a duplicate.)

ELEV_BASE="${ELEV_BASE:-https://s3.amazonaws.com/elevation-tiles-prod/skadi}"
# The source tile is 3601 square and shares its last row and column with its neighbours; only
# the unique 3600 x 3600 is kept, cut into 6 x 6 squares of 600.
ELEV_TILE_PX=3601
ELEV_SUB_PX=600
ELEV_SUBS=6

# elev_bands - every latitude band, south to north.
elev_bands() {
    ch_query "SELECT DISTINCT splitByChar('/', _path)[-2] AS band
              FROM s3('$ELEV_BASE/**/*.hgt.gz', NOSIGN, 'One')
              WHERE band != 'N90' ORDER BY band FORMAT TSV"
}

# elev_band_tiles <band> - how many tiles of this band this loader will take, which is one
# fewer than the mirror lists because the E180 column is skipped. See the header.
elev_band_tiles() {
    ch_query "SELECT countIf(NOT endsWith(splitByChar('/', _path)[-1], 'E180.hgt.gz'))
              FROM s3('$ELEV_BASE/$1/*.hgt.gz', NOSIGN, 'One')"
}

# elev_band_loaded <band> - tiles already recorded for this band.
elev_band_loaded() {
    ch_query "SELECT count() FROM \`$DB\`.elevation_files FINAL WHERE band = '$1'" 2>/dev/null || echo 0
}

# elev_select <band>
#
# THE BLOB NEVER REACHES THE ARRAY JOIN. Thirty-six rows have to come out of each tile, and the
# obvious spelling - ARRAY JOIN range(36) with raw_blob still in scope - replicates a 26 MB blob
# thirty-six times per tile. Instead the inner query builds the thirty-six squares as one
# Array(Array(Int16)) - the same 12.96 million samples, just grouped - and only that is unnested.
# An Array column is unnested by ARRAY JOIN rather than copied, so the cost is the data itself.
#
# THE SUB-TILE INDEX ARITHMETIC: square s (0..35) sits at sub_row = s / 6, sub_col = s % 6, and
# its k-th pixel (0..359,999) is pixel (sub_row * 600 + k / 600, sub_col * 600 + k % 600) of the
# 3601-wide source, which is 1-based index row * 3601 + col + 1.
elev_select() {
    local band="$1"
    cat <<SQL
WITH $ELEV_SUB_PX AS n, $ELEV_TILE_PX AS w, $ELEV_SUBS AS g
SELECT
    tile,
    lat_deg,
    lon_deg,
    toUInt8(intDiv(si - 1, g)) AS sub_row,
    toUInt8(modulo(si - 1, g)) AS sub_col,
    lat_deg + 1 - sub_row / g AS north,
    north - 1.0 / g AS south,
    lon_deg + sub_col / g AS west,
    west + 1.0 / g AS east,
    (north + south) / 2 AS lat,
    (west + east) / 2 AS lon,
    toUInt16(n) AS width,
    toUInt16(n) AS height,
    toFloat32(1) AS resolution_arcsec,
    -- Plausible heights only: this drops the -32768 voids AND the isolated corrupt samples the
    -- composite carries (32767 over the Mariana Trench, stray values past 20,000 m elsewhere).
    -- One bad pixel would otherwise set max_m for a whole square.
    arrayFilter(x -> x > -12000 AND x < 9000, elevation) AS real_m,
    if(empty(real_m), toInt16(0), toInt16(arrayMin(real_m))) AS min_m,
    if(empty(real_m), toInt16(0), toInt16(arrayMax(real_m))) AS max_m,
    if(empty(real_m), toFloat32(0), toFloat32(arrayAvg(real_m))) AS mean_m,
    toUInt32(arrayCount(x -> x = -32768, elevation)) AS void_pixels,
    toUInt32(n * n - length(real_m) - void_pixels) AS anomalous_pixels,
    toUInt32(arrayCount(x -> x <= 0, real_m)) AS below_sea_pixels,
    elevation
FROM (
    SELECT
        substring(splitByChar('/', _path)[-1], 1, 7) AS tile,
        toInt16(substring(tile, 2, 2)) * if(substring(tile, 1, 1) = 'N', 1, -1) AS lat_deg,
        toInt16(substring(tile, 5, 3)) * if(substring(tile, 4, 1) = 'E', 1, -1) AS lon_deg,
        -- The whole tile, native-endian, once.
        arrayMap(x -> byteSwap(x), reinterpret(raw_blob, 'Array(Int16)')) AS full,
        arrayMap(s -> arrayMap(k ->
            full[(intDiv(s, g) * n + intDiv(k, n)) * w + modulo(s, g) * n + modulo(k, n) + 1],
            range(n * n)), range(g * g)) AS squares
    FROM s3('$ELEV_BASE/$band/*.hgt.gz', NOSIGN, 'RawBLOB')
    -- Longitude 180 to 181 is longitude -180 to -179 under another name; see the header.
    WHERE lon_deg != 180
)
ARRAY JOIN squares AS elevation, arrayEnumerate(squares) AS si
SQL
}

# elev_load_band <band>
elev_load_band() {
    local band="$1" qid rows expected
    expected="$(elev_band_tiles "$band")"
    [ "${expected:-0}" -gt 0 ] || { warn "band $band: the mirror lists no tiles"; return 1; }
    qid="elev-$band-$(date -u +%s)"

    if ! ch_query "INSERT INTO \`$DB\`.elevation_tiles
            (tile, lat_deg, lon_deg, sub_row, sub_col, north, south, west, east, lat, lon,
             width, height, resolution_arcsec, min_m, max_m, mean_m, void_pixels,
             anomalous_pixels, below_sea_pixels, elevation)
          SELECT tile, lat_deg, lon_deg, sub_row, sub_col, north, south, west, east, lat, lon,
                 width, height, resolution_arcsec, min_m, max_m, mean_m, void_pixels,
                 anomalous_pixels, below_sea_pixels, elevation
          FROM ($(elev_select "$band"))" \
          --query_id "$qid" --max_memory_usage 60000000000 --max_block_size 4 \
          --max_insert_block_size 256 --max_download_threads 8 --max_threads 8; then
        warn "band $band: the insert failed"
        drop_parts_of elevation_tiles "$qid"
        return 1
    fi

    rows="$(inserted_rows "$qid")"
    # Thirty-six squares a tile, exactly. Anything else means a tile was short or the sub-tiling
    # arithmetic has drifted, and either way the band must not be recorded as done.
    if [ "${rows:-0}" != $(( expected * 36 )) ]; then
        warn "band $band: $rows rows from $expected tiles, expected $(( expected * 36 )); undoing"
        drop_parts_of elevation_tiles "$qid"
        return 1
    fi

    ch_query "INSERT INTO \`$DB\`.elevation_files (band, tile, bytes, rows_loaded, loaded_at)
              SELECT '$band', substring(splitByChar('/', _path)[-1], 1, 7), _size, 36, now()
              FROM s3('$ELEV_BASE/$band/*.hgt.gz', NOSIGN, 'One')
              WHERE NOT endsWith(splitByChar('/', _path)[-1], 'E180.hgt.gz')" >/dev/null
    log "band $band: $(printf "%'d" "$rows") squares from $expected tiles"
}
