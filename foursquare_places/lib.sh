fsq_latest_release() { aws s3 ls --no-sign-request s3://fsq-os-places-us-east-1/release/ | awk '{print $2}' | grep -o 'dt=[0-9-]*' | sed 's/dt=//' | sort | tail -n1; }
fsq_rebuild() {
    local dt="$1" base="https://fsq-os-places-us-east-1.s3.amazonaws.com/release/dt=$dt"
    full_load foursquare_categories "SELECT ifNull(category_id, '') AS category_id, toUInt8(ifNull(category_level, 0)) AS category_level, ifNull(category_name, '') AS category_name, ifNull(category_label, '') AS category_label,
        ifNull(level1_category_id, ''), ifNull(level1_category_name, ''), ifNull(level2_category_id, ''), ifNull(level2_category_name, ''), ifNull(level3_category_id, ''), ifNull(level3_category_name, ''),
        ifNull(level4_category_id, ''), ifNull(level4_category_name, ''), ifNull(level5_category_id, ''), ifNull(level5_category_name, ''), ifNull(level6_category_id, ''), ifNull(level6_category_name, '')
        FROM s3('$base/categories/parquet/*', NOSIGN, 'Parquet')"
    full_load foursquare_places "
        SELECT ifNull(fsq_place_id, '') AS fsq_place_id, ifNull(name, '') AS name, ifNull(latitude, 0) AS latitude, ifNull(longitude, 0) AS longitude,
               ifNull(address, '') AS address, ifNull(locality, '') AS locality, ifNull(region, '') AS region, ifNull(postcode, '') AS postcode, ifNull(admin_region, '') AS admin_region,
               ifNull(post_town, '') AS post_town, ifNull(po_box, '') AS po_box, ifNull(country, '') AS country,
               toDateOrNull(date_created) AS date_created, toDateOrNull(date_refreshed) AS date_refreshed, toDateOrNull(date_closed) AS date_closed,
               ifNull(tel, '') AS tel, ifNull(website, '') AS website, ifNull(email, '') AS email, ifNull(toString(facebook_id), '') AS facebook_id, ifNull(instagram, '') AS instagram, ifNull(twitter, '') AS twitter,
               arrayMap(x -> ifNull(x, ''), fsq_category_ids) AS fsq_category_ids, arrayMap(x -> ifNull(x, ''), fsq_category_labels) AS fsq_category_labels,
               ifNull(placemaker_url, '') AS placemaker_url, ifNull(geom, '') AS geom, bbox
        FROM s3('$base/places/parquet/*', NOSIGN, 'Parquet')
        SETTINGS $GEO_LOAD_SETTINGS"
}
