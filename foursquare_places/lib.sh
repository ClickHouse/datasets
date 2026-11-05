# Foursquare Open Source Places.
#
# The original bucket no longer has the data. This loader used to read
# s3://fsq-os-places-us-east-1/release/dt=<date>/, and that bucket now contains exactly two
# objects - LICENSE.txt and NOTICE.txt. Foursquare withdrew the files; the listing that drove
# the loader returns nothing, which is why `fsq_latest_release` came back empty and every run
# of this dataset failed on the first query.
#
# So the source is now the mirror on Source Cooperative, which holds four releases of the
# places table as GeoParquet and is the only copy of this data still being served openly. It
# carries `places/` only - there is no `categories/` directory - but nothing is lost, because
# every place row carries fsq_category_ids alongside fsq_category_labels, and the labels are
# the full path through the taxonomy: "Dining and Drinking > Restaurant". The category table is
# rebuilt from those, after the places are loaded, so the taxonomy comes out of data already on
# disk rather than out of a second pass over 60 GB.
#
# Apache 2.0, per the mirror's own README and the NOTICE the original bucket still serves.
FSQ_MIRROR="${FSQ_MIRROR:-https://data.source.coop/fused/fsq-os-places}"
FSQ_MIRROR_S3="${FSQ_MIRROR_S3:-s3://us-west-2.opendata.source.coop/fused/fsq-os-places}"

# The structure is declared so that `geometry` arrives as the bytes the file holds. Left to
# inference ClickHouse recognises the GeoParquet metadata and hands back a parsed Point, and
# the `geom` column of this table is the source's own WKB - 21 bytes per point - not a
# rendering of it. Everything else matches the file's own column order.
FSQ_STRUCTURE="fsq_place_id Nullable(String), name Nullable(String), latitude Nullable(Float64), longitude Nullable(Float64),
    address Nullable(String), locality Nullable(String), region Nullable(String), postcode Nullable(String),
    admin_region Nullable(String), post_town Nullable(String), po_box Nullable(String), country Nullable(String),
    date_created Nullable(String), date_refreshed Nullable(String), date_closed Nullable(String),
    tel Nullable(String), website Nullable(String), email Nullable(String), facebook_id Nullable(Int64),
    instagram Nullable(String), twitter Nullable(String),
    fsq_category_ids Array(Nullable(String)), fsq_category_labels Array(Nullable(String)),
    placemaker_url Nullable(String), geometry String,
    bbox Tuple(xmin Nullable(Float64), ymin Nullable(Float64), xmax Nullable(Float64), ymax Nullable(Float64))"

# fsq_latest_release - the newest release directory the mirror carries.
fsq_latest_release() {
    aws s3 ls --no-sign-request "$FSQ_MIRROR_S3/" 2>/dev/null \
        | awk '{print $2}' | tr -d '/' | grep -E '^[0-9]{4}-[0-9]{2}-[0-9]{2}$' | sort | tail -n1
}

fsq_rebuild() {
    local dt="$1"
    [ -n "$dt" ] || die "no release to load: the mirror listed none"

    full_load foursquare_places "
        SELECT ifNull(fsq_place_id, '') AS fsq_place_id, ifNull(name, '') AS name,
               ifNull(latitude, 0) AS latitude, ifNull(longitude, 0) AS longitude,
               ifNull(address, '') AS address, ifNull(locality, '') AS locality, ifNull(region, '') AS region,
               ifNull(postcode, '') AS postcode, ifNull(admin_region, '') AS admin_region,
               ifNull(post_town, '') AS post_town, ifNull(po_box, '') AS po_box, ifNull(country, '') AS country,
               toDateOrNull(date_created) AS date_created, toDateOrNull(date_refreshed) AS date_refreshed,
               toDateOrNull(date_closed) AS date_closed,
               ifNull(tel, '') AS tel, ifNull(website, '') AS website, ifNull(email, '') AS email,
               ifNull(toString(facebook_id), '') AS facebook_id, ifNull(instagram, '') AS instagram,
               ifNull(twitter, '') AS twitter,
               arrayMap(x -> ifNull(x, ''), fsq_category_ids) AS fsq_category_ids,
               arrayMap(x -> ifNull(x, ''), fsq_category_labels) AS fsq_category_labels,
               ifNull(placemaker_url, '') AS placemaker_url, geometry AS geom, bbox
        FROM s3('$FSQ_MIRROR/$dt/places/*.parquet', NOSIGN, 'Parquet', '$FSQ_STRUCTURE')
        SETTINGS $GEO_LOAD_SETTINGS"

    fsq_rebuild_categories
}

# fsq_rebuild_categories - the taxonomy, reconstructed from the places already loaded.
#
# A label is the whole path - "Business and Professional Services > Automotive Service >
# Automotive Repair Shop" - so the level is how many parts it has, the name is the last part,
# and each ancestor's id is the id of the category whose own label is that prefix. The ancestor
# lookup is a self-join rather than six correlated subqueries; there are only a couple of
# thousand distinct categories, so this is small and local once the places are in.
fsq_rebuild_categories() {
    # The two arrays are filtered to equal length BEFORE the ARRAY JOIN: 874 of the 103.5 million
    # places carry category ids with no labels at all, and ARRAY JOIN refuses the whole query
    # over them - "Sizes of ARRAY-JOIN-ed arrays do not match". They have no label to place in
    # the taxonomy, so dropping them costs nothing.
    local sel="WITH cats AS (
            SELECT DISTINCT id AS category_id, label AS category_label
            FROM (SELECT fsq_category_ids, fsq_category_labels FROM \`$DB\`.foursquare_places
                  WHERE length(fsq_category_ids) = length(fsq_category_labels)
                    AND notEmpty(fsq_category_labels))
            ARRAY JOIN fsq_category_ids AS id, fsq_category_labels AS label
            WHERE id != '' AND label != ''
        ),
        parts AS (
            SELECT category_id, category_label, splitByString(' > ', category_label) AS p FROM cats
        )
        SELECT
            p0.category_id AS category_id,
            toUInt8(length(p0.p)) AS category_level,
            p0.p[length(p0.p)] AS category_name,
            p0.category_label AS category_label"
    local n
    for n in 1 2 3 4 5 6; do
        sel="$sel,
            ifNull(a$n.category_id, '') AS level${n}_category_id,
            if(length(p0.p) >= $n, p0.p[$n], '') AS level${n}_category_name"
    done
    sel="$sel
        FROM parts AS p0"
    for n in 1 2 3 4 5 6; do
        sel="$sel
        LEFT JOIN cats AS a$n ON a$n.category_label = arrayStringConcat(arraySlice(p0.p, 1, $n), ' > ')"
    done
    full_load foursquare_categories "$sel"
}
