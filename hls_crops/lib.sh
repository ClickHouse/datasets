# HLS Multi-Temporal Crop Classification, from the Source Cooperative mirror.
#
# https://source.coop/clarkcga/multi-temporal-crop-classification  -  CC-BY-4.0.
# Clark University CGA, funded by NASA. doi:10.57967/hf/0955.
#
# 3,854 chips as 7,708 objects: a 1.8 MB 18-band GeoTIFF under hls/ and a 51 KB single-band mask
# under masks/, named chip_RRR_CCC_merged.tif and chip_RRR_CCC.mask.tif. 7.2 GB in total, no
# credentials, and the collection has not changed since August 2023 - this is a static load.
#
# The imagery, the labels and the split are three separate reads joined on the chip id, which is
# recoverable from each one: from the filename for the two rasters, and as the whole line for the
# split files. ClickHouse fetches the blobs from object storage with its own parallelism; a curl
# loop over 7,708 objects would take far longer and buy nothing.
#
# A two-digit prefix of the row is the unit of work. One insert for all 3,854 chips would hold
# 7 GB of blobs and the decoded band arrays in memory at once; chip_NN* splits it into 42
# non-empty groups of at most 212 chips, each independently counted, inserted and resumable. The
# groups are uneven - the grid rows run 002 to 429 and the sampling is denser in the Midwest -
# which is fine, because the check is per group against what the mirror lists for that group.
#
# Everything derived from the rasters is derived at load time, because the files are uncompressed
# and so the pixels are reachable with one reinterpret() per row. The band statistics and
# the per-class pixel counts cost about 30 ms a chip and are what let the table answer most
# questions without anyone decoding a GeoTIFF. See hls_crops.sql for the offsets.
#
# The position is taken from the file, not from the name. Each GeoTIFF carries a ModelTiepoint at
# a fixed offset giving its upper-left corner in EPSG:5070, and that is what albers_x/albers_y
# hold. The chip id also encodes the position - the grid is regular, origin (-2356095, 3172605),
# cell 6720 m - and the monitor asserts the two agree on all 3,854 chips. If the header layout
# ever shifted, the tie point would stop matching the grid and the load would be rejected rather
# than quietly placing every chip somewhere else.

HLS_CROPS_MIRROR="${HLS_CROPS_MIRROR:-https://data.source.coop/clarkcga/multi-temporal-crop-classification}"

# The fourteen classes, with the palette hls_crops_classes documents.
HLS_CROPS_CLASSES="
0|No Data|0|0|0
1|Natural Vegetation|147|204|109
2|Forest|28|99|48
3|Corn|255|211|0
4|Soybeans|38|112|0
5|Wetlands|128|179|179
6|Developed/Barren|155|155|155
7|Open Water|77|112|163
8|Winter Wheat|168|112|0
9|Alfalfa|255|166|226
10|Fallow/Idle Cropland|191|191|122
11|Cotton|255|38|38
12|Sorghum|255|158|11
13|Other|219|219|219
"

# hls_crops_load_classes - the lookup table, from the list above.
hls_crops_load_classes() {
    local values="" v n r g b
    while IFS='|' read -r v n r g b; do
        [ -n "$v" ] || continue
        values+="${values:+,}($v, '${n//\'/\'\'}', $r, $g, $b)"
    done <<<"$(printf '%s' "$HLS_CROPS_CLASSES" | sed '/^$/d')"
    ch_query "TRUNCATE TABLE IF EXISTS \`$DB\`.hls_crops_classes"
    ch_query "INSERT INTO \`$DB\`.hls_crops_classes (value, name, r, g, b) VALUES $values"
    log "hls_crops_classes: $(table_rows hls_crops_classes) classes"
}

# hls_crops_groups - the two-digit row prefixes that have chips, from the split files.
hls_crops_groups() {
    ch_query "
        SELECT DISTINCT substring(line, 6, 2) AS g
        FROM url('$HLS_CROPS_MIRROR/{training,validation}_data.txt', LineAsString)
        WHERE line != '' ORDER BY g FORMAT TSV"
}

# hls_crops_rows <group> - how many chips of this group are already loaded.
hls_crops_rows() {
    ch_query "SELECT count() FROM \`$DB\`.hls_crops WHERE startsWith(chip_id, 'chip_$1')" 2>/dev/null || echo 0
}

# hls_crops_select <group> - the INSERT ... SELECT for one two-digit group.
#
# The Albers inverse is spelled out because ClickHouse has no projection library and the chips
# are gridded in EPSG:5070, not in degrees. It is Snyder's closed form for an equal-area conic on
# the GRS80 ellipsoid with the EPSG:5070 parameters (standard parallels 29.5 and 45.5, origin
# 23 N 96 W), with the authalic-to-geodetic step done by its series rather than by iteration:
#
#     n, C, rho0 and qp are the cone constants, computed once from those parameters.
#     k2, k4, k6 are the series coefficients for GRS80's eccentricity.
#
# Round-tripping five points across CONUS through the forward projection and back returns them
# to within 1.6 mm, which is six orders of magnitude finer than the 30 m pixel.
hls_crops_select() {
    local g="$1"
    cat <<SQL
WITH
    1838 AS img_base, 1948 AS mask_base, 224 AS w, 18 AS nbands, 224 * 224 AS npx,
    6378137.0 AS ellipsoid_a, 0.60290276906576012 AS n, 1.3491820315609704 AS C,
    9928937.0042487811 AS rho0, 1.9955310874809387 AS qp, -96.0 AS lon0,
    0.0022392088734775406 AS k2, 0.0000028830840012083462 AS k4, 0.0000000050331827375871745 AS k6,
    splits AS (
        SELECT line AS chip_id,
               if(position(_path, 'training') > 0, 'training', 'validation') AS split
        FROM url('$HLS_CROPS_MIRROR/{training,validation}_data.txt', LineAsString)
        WHERE line != '' AND startsWith(line, 'chip_$g')
    ),
    chips AS (
        SELECT splitByChar('/', _path)[-1] AS f,
               substring(f, 1, length(f) - 11) AS chip_id,     -- strip '_merged.tif'
               raw_blob AS image
        FROM s3('$HLS_CROPS_MIRROR/hls/chip_${g}*_merged.tif', NOSIGN, 'RawBLOB')
    ),
    masks AS (
        SELECT splitByChar('/', _path)[-1] AS f,
               substring(f, 1, length(f) - 9) AS chip_id,      -- strip '.mask.tif'
               raw_blob AS mask
        FROM s3('$HLS_CROPS_MIRROR/masks/chip_${g}*.mask.tif', NOSIGN, 'RawBLOB')
    )
SELECT
    c.chip_id AS chip_id,
    s.split AS split,
    toUInt16(splitByChar('_', c.chip_id)[2]) AS grid_row,
    toUInt16(splitByChar('_', c.chip_id)[3]) AS grid_col,
    -- The ModelTiepointTag's fourth and fifth doubles: the upper-left corner in EPSG:5070.
    toInt32(reinterpretAsFloat64(substring(c.image, 1717, 8))) AS albers_x,
    toInt32(reinterpretAsFloat64(substring(c.image, 1725, 8))) AS albers_y,
    albers_x + 112 * 30 AS centre_x,
    albers_y - 112 * 30 AS centre_y,
    sqrt(centre_x * centre_x + (rho0 - centre_y) * (rho0 - centre_y)) AS rho,
    asin(greatest(-1, least(1, ((C - rho * rho * n * n / (ellipsoid_a * ellipsoid_a)) / n) / qp))) AS beta,
    degrees(beta + k2 * sin(2 * beta) + k4 * sin(4 * beta) + k6 * sin(6 * beta)) AS lat,
    lon0 + degrees(atan2(centre_x, rho0 - centre_y)) / n AS lon,
    toUInt16(w) AS width,
    toUInt16(w) AS height,
    toFloat32(30) AS resolution_m,
    arrayMap(b -> concat(['B02', 'B03', 'B04', 'B8A', 'B11', 'B12'][modulo(b - 1, 6) + 1],
                         '_t', toString(intDiv(b - 1, 6) + 1)), range(1, 19)) AS band_names,
    -- One decode of the whole cube, and it has to be reinterpret() RATHER THAN substring().
    -- The obvious spelling - arrayMap(p -> reinterpretAsInt16(substring(image, ...)), range(npx))
    -- - reads correctly and cannot run: a String column inside a lambda is replicated once per
    -- array element, so 50,176 pixels x 18 bands x a 1.8 MB blob asked the server for 1.49 TiB
    -- and was refused. reinterpret() converts the whole byte range to an Array(Int16) in one
    -- step, and an Array column captured by a lambda is not replicated - the same work then
    -- takes about 15 ms a chip. 903,168 samples, pixel-interleaved: sample b of pixel p is at
    -- 1-based index p * 18 + b.
    reinterpret(substring(c.image, img_base + 1), 'Array(Int16)') AS samples,
    arrayMap(b -> arrayFilter(x -> x != -9999, arrayMap(p -> samples[p * nbands + b], range(npx))),
             range(1, 19)) AS valid_bands,
    arrayMap(v -> if(empty(v), toInt16(0), toInt16(arrayMin(v))), valid_bands) AS band_min,
    arrayMap(v -> if(empty(v), toInt16(0), toInt16(arrayMax(v))), valid_bands) AS band_max,
    arrayMap(v -> if(empty(v), toFloat32(0), toFloat32(arrayAvg(v))), valid_bands) AS band_mean,
    toUInt32(arraySum(arrayMap(v -> npx - length(v), valid_bands))) AS nodata_samples,
    reinterpret(substring(m.mask, mask_base + 1), 'Array(UInt8)') AS mask_px,
    -- class_pixels[v + 1] is the number of pixels of class v, for v in 0..13.
    arrayMap(v -> toUInt32(countEqual(mask_px, toUInt8(v))), range(14)) AS class_pixels,
    toUInt8(indexOf(class_pixels, arrayMax(class_pixels)) - 1) AS dominant_class,
    c.image AS image,
    m.mask AS mask
FROM chips AS c
INNER JOIN masks AS m ON m.chip_id = c.chip_id
INNER JOIN splits AS s ON s.chip_id = c.chip_id
SQL
}

# hls_crops_load_group <group>
hls_crops_load_group() {
    local g="$1" qid rows expected
    qid="hls-crops-$g-$(date -u +%s%N)"

    # What the mirror lists for this group, asked for separately: the insert joins three sources
    # and a chip missing from any of them would simply not appear, which is exactly the silent
    # failure this is here to catch.
    expected="$(ch_query "
        SELECT count() FROM url('$HLS_CROPS_MIRROR/{training,validation}_data.txt', LineAsString)
        WHERE line != '' AND startsWith(line, 'chip_$g')" 2>/dev/null)"
    [ "${expected:-0}" -gt 0 ] || { warn "group $g: the split files list no chips"; return 1; }

    if ! ch_query "INSERT INTO \`$DB\`.hls_crops
            (chip_id, split, grid_row, grid_col, albers_x, albers_y, lat, lon,
             width, height, resolution_m, band_names, band_min, band_max, band_mean,
             nodata_samples, class_pixels, dominant_class, image, mask)
          SELECT chip_id, split, grid_row, grid_col, albers_x, albers_y, lat, lon,
                 width, height, resolution_m, band_names, band_min, band_max, band_mean,
                 nodata_samples, class_pixels, dominant_class, image, mask
          FROM ($(hls_crops_select "$g"))" \
          --query_id "$qid" --max_memory_usage 60000000000 --max_block_size 16 \
          --max_insert_block_size 64 --min_insert_block_size_rows 0 --min_insert_block_size_bytes 0; then
        warn "group $g: the insert failed"
        drop_parts_of hls_crops "$qid"
        return 1
    fi

    rows="$(inserted_rows "$qid")"
    if [ "${rows:-0}" != "$expected" ]; then
        warn "group $g: $rows chips arrived, the split files list $expected; undoing"
        drop_parts_of hls_crops "$qid"
        return 1
    fi
    log "group $g: $(printf "%'d" "$rows") chips"
}
