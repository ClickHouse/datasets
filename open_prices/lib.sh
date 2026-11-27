# Open Prices - crowdsourced product prices from Open Food Facts.
#
# https://huggingface.co/datasets/openfoodfacts/open-prices - ODbL. The same file is listed on
# data.gouv.fr ("Open Prices"), which links to the Hugging Face copy.
#
# One Parquet file, prices.parquet, holds every price in the database joined to its proof, its
# location and its product - 349 k rows and 83 MB on 2026-11-27. It is overwritten in place, so
# the table is replaced whole on every new export; prices are edited and deleted (moderation,
# duplicates, GDPR), and appending would keep rows Open Prices no longer has.
#
# The identity of an export is the SHA-256 Hugging Face reports as `x-linked-etag` on the
# resolve URL, before the redirect to its CDN. The update asks for it daily and downloads only
# when it changes.
#
# The Parquet is typed, and a SELECT that names a column the file lacks fails rather than
# returning defaults, so a renamed column stops the load - which is what we want. The schema's
# Nullable strings become empty strings and its Array(Nullable(String)) plain arrays.

OPEN_PRICES_URL="${OPEN_PRICES_URL:-https://huggingface.co/datasets/openfoodfacts/open-prices/resolve/main/prices.parquet}"

# open_prices_head -> "<sha256>\t<repo commit>\t<bytes>"
open_prices_head() {
    local h etag commit len
    h="$(curl -fsSI --max-time 120 "$OPEN_PRICES_URL")" || die "could not HEAD $OPEN_PRICES_URL"
    etag="$(grep -i '^x-linked-etag:' <<<"$h" | tr -d '\r"' | awk '{print $2}')"
    commit="$(grep -i '^x-repo-commit:' <<<"$h" | tr -d '\r' | awk '{print $2}')"
    len="$(grep -i '^x-linked-size:' <<<"$h" | tr -d '\r' | awk '{print $2}')"
    [ -n "$etag" ] || die "no x-linked-etag on $OPEN_PRICES_URL; cannot tell exports apart"
    printf '%s\t%s\t%s\n' "$etag" "${commit:-}" "${len:-0}"
}

# open_prices_select <parquet>
open_prices_select() {
    cat <<SQL
SELECT
    ifNull(product_code, '') AS product_code,
    toDate(date) AS date,
    toUInt64(id) AS id,
    ifNull(type, '') AS type,
    ifNull(product_name, '') AS product_name,
    ifNull(category_tag, '') AS category_tag,
    arrayMap(x -> ifNull(x, ''), labels_tags) AS labels_tags,
    arrayMap(x -> ifNull(x, ''), origins_tags) AS origins_tags,
    assumeNotNull(price) AS price,
    ifNull(price_is_discounted, false) AS price_is_discounted,
    price_without_discount,
    ifNull(discount_type, '') AS discount_type,
    ifNull(price_per, '') AS price_per,
    ifNull(currency, '') AS currency,
    receipt_quantity,
    ifNull(owner, '') AS owner,
    ifNull(source, '') AS source,
    arrayMap(x -> ifNull(x, ''), tags) AS tags,
    toUInt64OrNull(toString(duplicate_of)) AS duplicate_of,
    toDateTime64(assumeNotNull(created), 3, 'UTC') AS created,
    toDateTime64(assumeNotNull(updated), 3, 'UTC') AS updated,

    toUInt32OrNull(toString(proof_id)) AS proof_id,
    ifNull(proof_type, '') AS proof_type,
    ifNull(proof_file_path, '') AS proof_file_path,
    toDate(proof_date) AS proof_date,
    ifNull(proof_currency, '') AS proof_currency,
    toUInt32OrNull(toString(proof_receipt_price_count)) AS proof_receipt_price_count,
    proof_receipt_price_total,
    proof_receipt_online_delivery_costs,

    toUInt32OrNull(toString(location_id)) AS location_id,
    ifNull(location_type, '') AS location_type,
    ifNull(location_osm_type, '') AS location_osm_type,
    toUInt64OrNull(toString(location_osm_id)) AS location_osm_id,
    ifNull(location_osm_name, '') AS location_osm_name,
    ifNull(location_osm_display_name, '') AS location_osm_display_name,
    ifNull(location_osm_tag_key, '') AS location_osm_tag_key,
    ifNull(location_osm_tag_value, '') AS location_osm_tag_value,
    ifNull(location_osm_brand, '') AS location_osm_brand,
    ifNull(location_osm_address_postcode, '') AS location_osm_address_postcode,
    ifNull(location_osm_address_city, '') AS location_osm_address_city,
    ifNull(location_osm_address_country, '') AS location_osm_address_country,
    ifNull(location_osm_address_country_code, '') AS location_osm_address_country_code,
    location_osm_lat,
    location_osm_lon,
    ifNull(location_website_url, '') AS location_website_url,

    toUInt64OrNull(toString(product_id)) AS product_id,
    ifNull(product_product_name, '') AS product_product_name,
    ifNull(product_brands, '') AS product_brands,
    ifNull(product_quantity, '') AS product_quantity,
    product_product_quantity,
    ifNull(product_product_quantity_unit, '') AS product_product_quantity_unit,
    arrayMap(x -> ifNull(x, ''), product_categories_tags) AS product_categories_tags,
    arrayMap(x -> ifNull(x, ''), product_brands_tags) AS product_brands_tags,
    arrayMap(x -> ifNull(x, ''), product_labels_tags) AS product_labels_tags,
    ifNull(product_nutriscore_grade, '') AS product_nutriscore_grade,
    ifNull(product_ecoscore_grade, '') AS product_ecoscore_grade,
    toUInt8OrNull(toString(product_nova_group)) AS product_nova_group,
    ifNull(product_image_url, '') AS product_image_url,
    ifNull(product_source, '') AS product_source
FROM file('$1', Parquet)
SQL
}

# open_prices_run [force]
open_prices_run() {
    local force="${1:-0}" etag commit bytes dir f staging qid staged rows newest
    IFS=$'\t' read -r etag commit bytes < <(open_prices_head)
    [ -n "$etag" ] || die "could not read the export's headers"
    log "export $etag (commit ${commit:-?}), $(numfmt --to=iec "$bytes" 2>/dev/null || echo "$bytes")B"
    if [ "$force" != 1 ] && \
       [ "$(ch_query "SELECT count() FROM \`$DB\`.open_prices_snapshots FINAL WHERE etag = '$etag'")" != 0 ]; then
        log "export $etag is already loaded"
        return 0
    fi

    # Its own directory, holding nothing but the download; nothing is run from inside it.
    dir="$WORK_DIR/export"
    mkdir -p "$dir"
    f="$dir/prices.parquet"
    curl -fsSL --retry 5 --retry-all-errors --max-time 3600 -o "$f.part" "$OPEN_PRICES_URL" \
        || die "download failed"
    mv "$f.part" "$f"
    # The file is replaced in place; a size that does not match the HEAD means the body belongs
    # to a different export than the hash we are about to record.
    [ "$bytes" = 0 ] || [ "$(stat -c %s "$f")" = "$bytes" ] \
        || die "downloaded $(stat -c %s "$f") bytes, expected $bytes"
    [ "$(sha256sum "$f" | cut -d' ' -f1)" = "$etag" ] \
        || die "the download does not hash to $etag; the export changed while we read it"

    staging="$(create_staging open_prices)"
    qid="open_prices-$etag"
    INSERT_QUERY_ID="$qid" ch_insert_local "$staging" "$(open_prices_select "$f")"
    staged="$(inserted_rows "$qid")"
    rows="$(ch_query "SELECT count() FROM \`$DB\`.\`$staging\`")"
    [ "$rows" = "$staged" ] || die "staged $rows rows but the insert reports $staged"
    # 349,024 on 2026-11-27, and the database has only grown; a far smaller export is broken.
    [ "$rows" -ge "${OPEN_PRICES_MIN_ROWS:-300000}" ] \
        || die "staging holds only $rows prices; refusing to replace the table"
    [ "$(ch_query "SELECT count() = uniqExact(id) FROM \`$DB\`.\`$staging\`")" = 1 ] \
        || die "staging repeats a price id"
    newest="$(ch_query "SELECT max(created) FROM \`$DB\`.\`$staging\`")"
    replace_from_staging open_prices "$staging"

    ch_query "INSERT INTO \`$DB\`.open_prices_snapshots VALUES
              ('$etag', '$commit', $bytes, $rows, '$newest', now())"
    rm -f "$f"
    log "loaded $(printf "%'d" "$rows") prices from export $etag"
}
