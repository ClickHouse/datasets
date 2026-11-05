# EuroSAT (multispectral), from the Source Cooperative mirror.
#
# https://source.coop/nlebovits/eurosat-ms  -  the original is CC BY 4.0 (Helber et al., 2019).
#
# The imagery and the metadata are two separate reads, joined on the tile directory. The mirror
# lays each patch out as <class>/<class>-<n>/data.tif beside <class>-<n>.json, so there is no
# single file carrying both. ClickHouse fetches each set in parallel from object storage - the
# blobs as RawBLOB, the STAC as JSONAsString - and `_path` is what ties them together: the
# directory name is the tile id and its parent is the label.
#
# No curl loop. 27,000 patches means 54,000 objects, and fetching them one at a time over HTTPS
# would take most of an hour; the server does it with its own parallelism in a few minutes.
#
# A class is the unit. Ten of them, 2,700 patches each, loaded and counted separately so an
# interrupted run resumes at the class it reached.
EUROSAT_MIRROR="${EUROSAT_MIRROR:-https://data.source.coop/nlebovits/eurosat-ms}"
EUROSAT_LABELS="${EUROSAT_LABELS:-annual-crop forest herbaceous-vegetation highway industrial pasture permanent-crop residential river sea-lake}"

# eurosat_rows <label>
eurosat_rows() {
    ch_query "SELECT count() FROM \`$DB\`.eurosat WHERE label = '$1'" 2>/dev/null || echo 0
}

# eurosat_load_label <label>
#
# The join key is the tile directory, extracted from _path: for
# 'nlebovits/eurosat-ms/forest/forest-12/data.tif' that is 'forest-12', which is also the id
# the STAC file carries. Taking it from the path rather than from the JSON means a patch whose
# metadata is malformed is dropped by the join instead of arriving mislabelled.
eurosat_load_label() {
    local l="$1" qid rows expected
    qid="eurosat-$l-$(date -u +%s%N)"

    expected="$(ch_query "SELECT count() FROM s3('$EUROSAT_MIRROR/$l/$l-*/$l-*.json', NOSIGN, 'JSONAsString')" 2>/dev/null)"
    [ "${expected:-0}" -gt 0 ] || { warn "$l: the mirror lists no patches"; return 1; }

    if ! ch_query "INSERT INTO \`$DB\`.eurosat
            (id, label, lat, lon, bbox_min_lon, bbox_min_lat, bbox_max_lon, bbox_max_lat,
             crs, width, height, resolution_m, band_names, band_min, band_max, band_mean, band_stddev, image)
          WITH
            meta AS (
                SELECT
                    splitByChar('/', _path)[-2] AS tile,
                    JSONExtractFloat(json, 'bbox', 1) AS min_lon,
                    JSONExtractFloat(json, 'bbox', 2) AS min_lat,
                    JSONExtractFloat(json, 'bbox', 3) AS max_lon,
                    JSONExtractFloat(json, 'bbox', 4) AS max_lat,
                    JSONExtractString(json, 'properties', 'proj:code') AS crs,
                    JSONExtract(json, 'properties', 'proj:shape', 'Array(UInt16)') AS shape,
                    JSONExtractFloat(json, 'properties', 'raster:spatial_resolution') AS res,
                    JSONExtract(json, 'properties', 'bands',
                        'Array(Tuple(name String, data_type String, statistics Tuple(minimum Float64, maximum Float64, mean Float64, stddev Float64)))') AS bands
                FROM s3('$EUROSAT_MIRROR/$l/$l-*/$l-*.json', NOSIGN, 'JSONAsString')
            ),
            blobs AS (
                SELECT splitByChar('/', _path)[-2] AS tile, raw_blob AS image
                FROM s3('$EUROSAT_MIRROR/$l/$l-*/data.tif', NOSIGN, 'RawBLOB')
            )
          SELECT
            m.tile AS id,
            '$l' AS label,
            (m.min_lat + m.max_lat) / 2 AS lat,
            (m.min_lon + m.max_lon) / 2 AS lon,
            m.min_lon, m.min_lat, m.max_lon, m.max_lat,
            m.crs AS crs,
            if(length(m.shape) >= 2, m.shape[2], 0) AS width,
            if(length(m.shape) >= 1, m.shape[1], 0) AS height,
            toFloat32(m.res) AS resolution_m,
            arrayMap(b -> b.1, m.bands) AS band_names,
            arrayMap(b -> toFloat32(b.3.1), m.bands) AS band_min,
            arrayMap(b -> toFloat32(b.3.2), m.bands) AS band_max,
            arrayMap(b -> toFloat32(b.3.3), m.bands) AS band_mean,
            arrayMap(b -> toFloat32(b.3.4), m.bands) AS band_stddev,
            b.image AS image
          FROM meta AS m
          INNER JOIN blobs AS b ON b.tile = m.tile" \
          --query_id "$qid" --max_memory_usage 40000000000; then
        warn "$l: the insert failed"
        drop_parts_of eurosat "$qid"
        return 1
    fi

    rows="$(inserted_rows "$qid")"
    # The classes are not balanced, which is easy to assume and wrong: EuroSAT's 27,000 patches
    # are split 3,000 / 2,500 / 2,000 across the ten labels, not 2,700 each. So the count to
    # check against is the number of STAC files the class actually has, asked for separately -
    # the join that builds the rows could drop a patch whose metadata or image is missing, and
    # that is exactly what this is here to catch.
    if [ "${rows:-0}" != "$expected" ]; then
        warn "$l: $rows patches arrived, the mirror has $expected; undoing"
        drop_parts_of eurosat "$qid"
        return 1
    fi
    log "$l: $(printf "%'d" "$rows") patches"
}
