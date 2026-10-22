# Multi-Temporal Cloud Gap Imputation With HLS Data Across CONUS, from the Source Cooperative
# mirror.
#
# https://source.coop/clarkcga/hls-multi-temporal-cloud-gap-imputation  -  CC-BY-4.0.
# Clark University CGA, funded by NASA. doi:10.5281/zenodo.11281740.
#
# 16.9 GiB in 29,522 objects: 7,851 cloud-free 18-band chips of 1,808,174 bytes, 1,620 masked
# copies of the validation ones, 20,048 single-band cloud masks of 50,588 bytes, and two
# catalogue CSVs. No credentials, and the collection has not changed since 2024 - a static load.
#
# THE SAME SHAPE AND THE SAME GRID AS hls_crops, from the same group - which is why the loaders
# look alike, and why chip_id joins the two tables. 3,845 of hls_crops' 3,854 chips are here,
# 3,841 of them as the byte-identical GeoTIFF. That the grid really is shared is checked rather
# than assumed: the monitor compares the tie point each file carries against the grid its name
# encodes, the same assertion hls_crops makes.
#
# THE CATALOGUE IS THE ONLY SOURCE OF THE DATES, and it also lists things that are not there.
# chip_catalog.csv has 7,852 rows but one has no file under its own name (see below);
# cloud_catalog.csv has 21,648 rows of which the 1,600 marked 'validate' were never published.
# So the catalogue is joined to the files with an INNER JOIN in the direction of the files, and
# each group is counted against the files the mirror lists rather than against the catalogue.
#
# THE VALIDATION CHIPS ARE MISFILED AT SOURCE, BY EXACTLY ONE POSITION, AND THIS LOADER DOES NOT
# TRUST THE FILENAME BECAUSE OF IT.
#
# Sort the 1,621 validation chip ids; the file named v[i] holds the imagery of v[i+1]. This
# holds for 1,619 of 1,619 consecutive pairs, for the ground truth and the masked copy alike,
# and it explains the missing file: v[0]'s imagery (chip_002_060) was never published, and
# v[1620]'s (chip_421_329) was published under v[1619]'s name. All 6,231 training chips and all
# 20,048 cloud masks are named correctly; only this one set of 1,620 is shifted.
#
# Three independent things say the raster is right and the name is wrong:
#   - the ModelTiepoint in each GeoTIFF lands exactly on the next chip's grid cell;
#   - the catalogue's own chip_x / chip_y for that next chip agree with it to within a pixel;
#   - the file named chip_031_111 is byte-for-byte hls_crops' chip_032_079, and hls_crops has
#     no chip_031_111 at all.
#
# So chip_id IS DERIVED FROM THE TIE POINT, never from the filename: the grid is regular with
# origin (-2356095, 3172605) and 6720 m cells, so the corner coordinates name the cell. That is
# correct for the training chips, where filename and tie point agree, and correct for the
# validation chips, where they do not - AND IT STAYS CORRECT IF THE SOURCE IS EVER FIXED, which
# a hardcoded shift would not. The published name is kept in `source_filename` so the defect
# stays visible and reproducible, and the masked copy is joined on that name rather than on the
# chip id, because it carries the same wrong one.
#
# A TWO-DIGIT PREFIX OF THE GRID ROW IS THE UNIT OF WORK, as in hls_crops: 42 groups of at most
# 415 chips, and 34 of at most 2,076 masks, each independently counted and resumable. One insert
# for all of it would hold the whole 16.9 GiB and its decoded arrays in memory at once.

HLS_GAPFILL_MIRROR="${HLS_GAPFILL_MIRROR:-https://data.source.coop/clarkcga/hls-multi-temporal-cloud-gap-imputation}"

# The catalogue's columns, positionally. Read as declared rather than inferred: chip_id is
# 'chip_003_062' and the dates are 'YYYY/mm/dd', neither of which inference gets right.
HLS_GAPFILL_CHIP_CAT_STRUCTURE="chip_id String, chip_x Float64, chip_y Float64, tile String,
    valid_first Float64, valid_second Float64, valid_third Float64,
    bad_pct_first Float64, bad_pct_second Float64, bad_pct_third Float64,
    first_image_date String, second_image_date String, third_image_date String,
    bad_pct_max Float64, na_count Float64, usage String"
HLS_GAPFILL_CLOUD_CAT_STRUCTURE="cloud_mask_id String, cloud_pct Float64, usage String, bin String"

# The Albers inverse, EPSG:5070 on GRS80, as in hls_crops/lib.sh - the cone constants and the
# authalic series coefficients, which round-trip to within 1.6 mm across CONUS.
hls_gapfill_albers() {
    cat <<'SQL'
    6378137.0 AS ellipsoid_a, 0.60290276906576012 AS n, 1.3491820315609704 AS C,
    9928937.0042487811 AS rho0, 1.9955310874809387 AS qp, -96.0 AS lon0,
    0.0022392088734775406 AS k2, 0.0000028830840012083462 AS k4, 0.0000000050331827375871745 AS k6,
SQL
}

# hls_gapfill_chip_groups / hls_gapfill_cloud_groups - the two-digit prefixes that have files.
hls_gapfill_chip_groups() {
    ch_query "
        SELECT DISTINCT substring(splitByChar('/', _path)[-1], 6, 2) AS g
        FROM s3('$HLS_GAPFILL_MIRROR/{train,test}/hls_chips/chip_*.tif', NOSIGN, 'One')
        ORDER BY g FORMAT TSV"
}
hls_gapfill_cloud_groups() {
    ch_query "
        SELECT DISTINCT substring(splitByChar('/', _path)[-1], 6, 2) AS g
        FROM s3('$HLS_GAPFILL_MIRROR/train/cloud_masks/chip_*_cmask.tif', NOSIGN, 'One')
        ORDER BY g FORMAT TSV"
}

hls_gapfill_chip_rows()  { ch_query "SELECT count() FROM \`$DB\`.hls_gapfill_chips WHERE startsWith(source_filename, 'chip_$1')" 2>/dev/null || echo 0; }
hls_gapfill_cloud_rows() { ch_query "SELECT count() FROM \`$DB\`.hls_gapfill_cloud_masks WHERE startsWith(mask_id, 'chip_$1')" 2>/dev/null || echo 0; }

# hls_gapfill_chip_select <group>
#
# THE MASKED COPY IS JOINED WITH ITSELF MISSING, which is how masked_pixels avoids a special
# case. A training chip has no masked file, so the LEFT JOIN yields '' and `mk` below falls back
# to the chip's own imagery - whereupon the two all-zero-pixel counts are identical and the
# difference is exactly zero, which is the right answer. Writing it as if(empty(masked), ...)
# would not help: ClickHouse's if() evaluates both branches for every row.
#
# THE CATALOGUE IS READ WHOLE RATHER THAN FILTERED TO THE GROUP. The group is a prefix of the
# published filename, and a misfiled validation chip resolves to an id that may sit in the next
# prefix, so filtering the catalogue by the same prefix would drop it. It is 7,852 rows.
hls_gapfill_chip_select() {
    local g="$1"
    cat <<SQL
WITH
    1838 AS img_base, 224 AS w, 18 AS nbands, 224 * 224 AS npx,
    catalogue AS (
        SELECT chip_id, chip_x, chip_y, tile, usage,
               [toDate(replaceAll(first_image_date, '/', '-')),
                toDate(replaceAll(second_image_date, '/', '-')),
                toDate(replaceAll(third_image_date, '/', '-'))] AS image_dates,
               [toUInt32(valid_first), toUInt32(valid_second), toUInt32(valid_third)] AS valid_pixels,
               [toFloat32(bad_pct_first), toFloat32(bad_pct_second), toFloat32(bad_pct_third)] AS bad_pct,
               toUInt32(na_count) AS na_count
        FROM url('$HLS_GAPFILL_MIRROR/chip_catalog.csv', CSVWithNames, '$HLS_GAPFILL_CHIP_CAT_STRUCTURE')
    ),
    chips AS (
        SELECT splitByChar('/', _path)[-1] AS f,
               substring(f, 1, length(f) - 4) AS source_filename,   -- strip '.tif'
               raw_blob AS image,
               -- The ModelTiepointTag's fourth and fifth doubles: the upper-left corner in
               -- EPSG:5070. THIS, NOT THE FILENAME, SAYS WHICH CELL THE RASTER IS.
               toInt32(reinterpretAsFloat64(substring(raw_blob, 1717, 8))) AS albers_x,
               toInt32(reinterpretAsFloat64(substring(raw_blob, 1725, 8))) AS albers_y,
               toUInt16(intDiv(albers_x + 2356095, 6720)) AS grid_col,
               toUInt16(intDiv(3172605 - albers_y, 6720)) AS grid_row,
               concat('chip_', leftPad(toString(grid_row), 3, '0'),
                        '_', leftPad(toString(grid_col), 3, '0')) AS chip_id
        FROM s3('$HLS_GAPFILL_MIRROR/{train,test}/hls_chips/chip_${g}*.tif', NOSIGN, 'RawBLOB')
    ),
    masked AS (
        SELECT splitByChar('/', _path)[-1] AS f,
               substring(f, 1, length(f) - 11) AS source_filename,  -- strip '_masked.tif'
               raw_blob AS masked_image
        FROM s3('$HLS_GAPFILL_MIRROR/test/hls_masked/chip_${g}*_masked.tif', NOSIGN, 'RawBLOB')
    )
SELECT
    c.chip_id AS chip_id,
    c.source_filename AS source_filename,
    cat.usage AS split,
    c.grid_row AS grid_row,
    c.grid_col AS grid_col,
    c.albers_x AS albers_x,
    c.albers_y AS albers_y,
    cat.chip_y AS lat,
    cat.chip_x AS lon,
    cat.tile AS hls_tile,
    cat.image_dates AS image_dates,
    toUInt16(w) AS width,
    toUInt16(w) AS height,
    toFloat32(30) AS resolution_m,
    arrayMap(b -> concat(['B02', 'B03', 'B04', 'B8A', 'B11', 'B12'][modulo(b - 1, 6) + 1],
                         '_t', toString(intDiv(b - 1, 6) + 1)), range(1, 19)) AS band_names,
    reinterpret(substring(c.image, img_base + 1), 'Array(Int16)') AS samples,
    arrayMap(b -> arrayFilter(x -> x != -9999, arrayMap(p -> samples[p * nbands + b], range(npx))),
             range(1, 19)) AS valid_bands,
    arrayMap(v -> if(empty(v), toInt16(0), toInt16(arrayMin(v))), valid_bands) AS band_min,
    arrayMap(v -> if(empty(v), toInt16(0), toInt16(arrayMax(v))), valid_bands) AS band_max,
    arrayMap(v -> if(empty(v), toFloat32(0), toFloat32(arrayAvg(v))), valid_bands) AS band_mean,
    toUInt32(arraySum(arrayMap(v -> npx - length(v), valid_bands))) AS nodata_samples,
    cat.valid_pixels AS valid_pixels,
    cat.bad_pct AS bad_pct,
    cat.na_count AS na_count,
    -- Falls back to the chip's own imagery where there is no masked copy; see above.
    reinterpret(substring(if(empty(m.masked_image), c.image, m.masked_image), img_base + 1),
                'Array(Int16)') AS mk,
    arrayMap(s -> toUInt32(greatest(0,
        arrayCount(p -> mk[p * nbands + s * 6 + 1] = 0 AND mk[p * nbands + s * 6 + 2] = 0
                    AND mk[p * nbands + s * 6 + 3] = 0 AND mk[p * nbands + s * 6 + 4] = 0
                    AND mk[p * nbands + s * 6 + 5] = 0 AND mk[p * nbands + s * 6 + 6] = 0, range(npx))
      - arrayCount(p -> samples[p * nbands + s * 6 + 1] = 0 AND samples[p * nbands + s * 6 + 2] = 0
                    AND samples[p * nbands + s * 6 + 3] = 0 AND samples[p * nbands + s * 6 + 4] = 0
                    AND samples[p * nbands + s * 6 + 5] = 0 AND samples[p * nbands + s * 6 + 6] = 0, range(npx)))),
        range(3)) AS masked_pixels,
    c.image AS image,
    m.masked_image AS masked_image
FROM chips AS c
INNER JOIN catalogue AS cat ON cat.chip_id = c.chip_id
LEFT JOIN masked AS m ON m.source_filename = c.source_filename
SQL
}

# hls_gapfill_cloud_select <group>
hls_gapfill_cloud_select() {
    local g="$1"
    cat <<SQL
WITH
    412 AS mask_base, 224 * 224 AS npx,
$(hls_gapfill_albers)
    catalogue AS (
        SELECT cloud_mask_id, toFloat32(cloud_pct) AS cloud_pct, bin
        FROM url('$HLS_GAPFILL_MIRROR/cloud_catalog.csv', CSVWithNames, '$HLS_GAPFILL_CLOUD_CAT_STRUCTURE')
        WHERE startsWith(cloud_mask_id, 'chip_$g')
    ),
    masks AS (
        SELECT splitByChar('/', _path)[-1] AS f,
               substring(f, 1, length(f) - 4) AS mask_id,          -- strip '.tif'
               raw_blob AS mask
        FROM s3('$HLS_GAPFILL_MIRROR/train/cloud_masks/chip_${g}*_cmask.tif', NOSIGN, 'RawBLOB')
    )
SELECT
    m.mask_id AS mask_id,
    arrayStringConcat(arraySlice(splitByChar('_', m.mask_id), 1, 3), '_') AS chip_id,
    toUInt8(splitByChar('_', m.mask_id)[4]) AS variant,
    cat.cloud_pct AS cloud_pct,
    reinterpret(substring(m.mask, mask_base + 1), 'Array(UInt8)') AS pixels,
    toUInt32(countEqual(pixels, toUInt8(1))) AS cloud_pixels,
    cat.bin AS bin,
    toUInt16(splitByChar('_', m.mask_id)[2]) AS grid_row,
    toUInt16(splitByChar('_', m.mask_id)[3]) AS grid_col,
    toInt32(reinterpretAsFloat64(substring(m.mask, 297, 8))) AS albers_x,
    toInt32(reinterpretAsFloat64(substring(m.mask, 305, 8))) AS albers_y,
    albers_x + 112 * 30 AS centre_x,
    albers_y - 112 * 30 AS centre_y,
    sqrt(centre_x * centre_x + (rho0 - centre_y) * (rho0 - centre_y)) AS rho,
    asin(greatest(-1, least(1, ((C - rho * rho * n * n / (ellipsoid_a * ellipsoid_a)) / n) / qp))) AS beta,
    degrees(beta + k2 * sin(2 * beta) + k4 * sin(4 * beta) + k6 * sin(6 * beta)) AS lat,
    lon0 + degrees(atan2(centre_x, rho0 - centre_y)) / n AS lon,
    m.mask AS mask
FROM masks AS m
INNER JOIN catalogue AS cat ON cat.cloud_mask_id = m.mask_id
SQL
}

# hls_gapfill_load <chips|clouds> <group>
hls_gapfill_load() {
    local kind="$1" g="$2" qid rows expected table cols glob
    case "$kind" in
        chips)
            table=hls_gapfill_chips
            glob="$HLS_GAPFILL_MIRROR/{train,test}/hls_chips/chip_${g}*.tif"
            cols="chip_id, source_filename, split, grid_row, grid_col, albers_x, albers_y, lat, lon, hls_tile,
                  image_dates, width, height, resolution_m, band_names, band_min, band_max,
                  band_mean, nodata_samples, valid_pixels, bad_pct, na_count, masked_pixels,
                  image, masked_image" ;;
        clouds)
            table=hls_gapfill_cloud_masks
            glob="$HLS_GAPFILL_MIRROR/train/cloud_masks/chip_${g}*_cmask.tif"
            cols="mask_id, chip_id, variant, cloud_pct, cloud_pixels, bin, grid_row, grid_col,
                  albers_x, albers_y, lat, lon, mask" ;;
        *) die "unknown kind $kind" ;;
    esac
    qid="hls-gapfill-$kind-$g-$(date -u +%s%N)"

    # What the mirror lists, asked for separately. The insert joins the files to a catalogue
    # that is known to list rows with no file, so a chip silently dropped by that join is the
    # failure this is here to catch.
    expected="$(ch_query "SELECT count() FROM s3('$glob', NOSIGN, 'One')" 2>/dev/null)"
    [ "${expected:-0}" -gt 0 ] || { warn "$kind group $g: the mirror lists no files"; return 1; }

    if ! ch_query "INSERT INTO \`$DB\`.\`$table\` ($cols)
          SELECT $cols FROM ($(hls_gapfill_${kind%s}_select "$g"))" \
          --query_id "$qid" --max_memory_usage 60000000000 --max_block_size 16 \
          --max_insert_block_size 64 --min_insert_block_size_rows 0 --min_insert_block_size_bytes 0; then
        warn "$kind group $g: the insert failed"
        drop_parts_of "$table" "$qid"
        return 1
    fi

    rows="$(inserted_rows "$qid")"
    if [ "${rows:-0}" != "$expected" ]; then
        warn "$kind group $g: $rows rows arrived, the mirror has $expected files; undoing"
        drop_parts_of "$table" "$qid"
        return 1
    fi
    log "$kind group $g: $(printf "%'d" "$rows") rows"
}
