overture_latest_release() { aws s3 ls --no-sign-request s3://overturemaps-us-west-2/release/ | awk '{print $2}' | tr -d / | grep -E '^[0-9]{4}-[0-9]{2}-[0-9]{2}\.[0-9]+$' | sort | tail -n1; }
overture_rebuild() {
    local rel="$1"
    geo_rebuild overture_buildings "
        SELECT (bbox.ymin + bbox.ymax) / 2 AS lat, (bbox.xmin + bbox.xmax) / 2 AS lon, ifNull(names.primary, '') AS name, ifNull(class, '') AS class, ifNull(subtype, '') AS subtype,
               toFloat32(ifNull(height, 0)) AS height, toInt16(ifNull(num_floors, 0)) AS num_floors, ifNull(roof_shape, '') AS roof_shape
        FROM s3('https://overturemaps-us-west-2.s3.us-west-2.amazonaws.com/release/$rel/theme=buildings/type=building/*.parquet', NOSIGN, 'Parquet')
        WHERE (bbox.ymin + bbox.ymax) / 2 > -85.0511 AND (bbox.ymin + bbox.ymax) / 2 < 85.0511
        SETTINGS $GEO_LOAD_SETTINGS" overture_buildings_sample10
}
