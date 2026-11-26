# Open Food Facts: every product in the database, reloaded whole from the daily JSONL export.
#
# https://static.openfoodfacts.org/data/openfoodfacts-products.jsonl.gz - about 14 GB of gzip,
# one JSON document per product, the same document the product API returns. Open Food Facts
# rebuilds it every night; the URL redirects to an S3 object in their own bucket and carries no
# date, so the ETag is its identity.
#
# Why the JSONL and not one of the other exports:
#   - the CSV (`en.openfoodfacts.org.products.csv.gz`) is a flattened subset of ~200 columns,
#     English-centred, and drops the ingredient tree, the per-language names and the packaging;
#   - the Parquet on Hugging Face (`openfoodfacts/product-database`) is derived from this file;
#   - the MongoDB dump is the same documents in BSON, larger, and needs mongorestore.
#
# There is no incremental form that can stand alone. The daily deltas under /data/delta/ hold
# changed products but not deletions, and products are deleted (duplicates merged, spam), so
# appending would keep rows the database itself no longer has. Every load replaces the table.
#
# One download a day, of a file published for exactly that. OFF_UA identifies us, as their
# reuse page asks; do not remove it.

OFF_URL="${OFF_URL:-https://static.openfoodfacts.org/data/openfoodfacts-products.jsonl.gz}"
OFF_UA="${OFF_UA:-ClickHouse public datasets (datasets@clickhouse.com)}"

# off_head -> "<etag>\t<last-modified epoch>\t<bytes>"
#
# Follows the redirect to S3 and reads the headers of the object itself. The ETag of a multipart
# upload ("...-824") is not an MD5 of anything, which does not matter: it only has to change when
# the object does.
off_head() {
    local h etag lm len
    h="$(curl -fsSIL --max-time 120 -A "$OFF_UA" "$OFF_URL")" \
        || die "could not HEAD $OFF_URL"
    # -L prints the headers of every hop; the last block is the object's.
    h="$(awk 'BEGIN{RS="\r?\n\r?\n"} NF{last=$0} END{print last}' <<<"$h")"
    etag="$(grep -i '^etag:' <<<"$h" | tr -d '\r"' | awk '{print $2}')"
    lm="$(grep -i '^last-modified:' <<<"$h" | cut -d' ' -f2- | tr -d '\r')"
    len="$(grep -i '^content-length:' <<<"$h" | tr -d '\r' | awk '{print $2}')"
    [ -n "$etag" ] || die "no ETag on $OFF_URL; cannot tell exports apart"
    printf '%s\t%s\t%s\n' "$etag" "$(date -u -d "${lm:-now}" +%s)" "${len:-0}"
}

# off_have <etag> -> 0 if that export is already loaded
off_have() {
    [ "$(ch_query "SELECT count() FROM \`$DB\`.openfoodfacts_snapshots FINAL WHERE etag = '$1'")" != 0 ]
}

# The SELECT that turns the export into our table. It runs in `clickhouse local`.
#
# Each document is parsed once, by a single JSONExtract into a named Tuple, rather than once per
# column - the median document is 23 KB and there are several million of them.
#
# JSONExtract's coercions are what we want here and were checked one by one: a number written as
# a string ("30") parses as the number, anything that is not a number ("3,5", "", "abc") becomes
# NULL rather than 0, and a string where an array was expected becomes []. That matters because
# the source is typed loosely - serving_quantity is a JSON string in about a quarter of products,
# product_quantity and ingredients_n are sometimes strings, last_updated_t is sometimes a double.
#
# Nutrition comes in two shapes, and a document has one or the other. The older one is a flat
# `nutriments` object (`fat_100g`, `fat_serving`, `fat_unit`, ...). In 2025-26 Open Food Facts
# moved to `nutrition`: the `input_sets` as entered (per 100 g, per serving, as sold, prepared, by
# the manufacturer, from the packaging photo) and one `aggregated_set` it computes from them,
# per 100 g or 100 ml, in grams, with each nutrient's `source`. Most of the database is in the new
# shape and its old `nutriments` is empty - which is how the first load of this table came out
# with nutrition facts for 18% of products instead of most of them.
#
# Both become the same thing here: values per 100 g or 100 ml, named without a suffix ('fat',
# 'energy-kcal', 'energy' in kJ). From the new shape, the aggregated set, excluding what it marks
# as `estimate` - values Open Food Facts derives from the ingredient list, which go to
# nutriments_estimated instead, so that the nutrient columns mean "the label says". From the old
# shape, the `_100g` keys. The handful of aggregated sets that are per 1 kg are left out rather
# than rescaled. NOVA and the Nutri-Score points are scores, not nutrients, and are dropped from
# both maps; they have their own columns.
#
# The nutrient columns are NULL when the product does not state the nutrient. Zero is a real
# value - a fat content of 0 g is information - so a missing value must not become one.
off_select() {
    local f="$1"
    cat <<EOF
WITH
    JSONExtract(json, 'Tuple(
        code String,
        _id String,
        product_type String,
        created_t Nullable(Float64),
        last_modified_t Nullable(Float64),
        last_updated_t Nullable(Float64),
        last_image_t Nullable(Float64),
        creator String,
        last_editor String,
        rev Nullable(Float64),
        lang String,
        obsolete String,
        product_name String,
        generic_name String,
        quantity String,
        product_quantity Nullable(Float64),
        product_quantity_unit String,
        serving_size String,
        serving_quantity Nullable(Float64),
        brands String,
        brands_tags Array(String),
        brand_owner String,
        categories String,
        categories_tags Array(String),
        labels_tags Array(String),
        origins_tags Array(String),
        manufacturing_places String,
        emb_codes_tags Array(String),
        stores String,
        countries_tags Array(String),
        packaging_tags Array(String),
        packaging_materials_tags Array(String),
        ingredients_text String,
        ingredients_lc String,
        ingredients_n Nullable(Float64),
        ingredients_tags Array(String),
        ingredients_analysis_tags Array(String),
        additives_n Nullable(Float64),
        additives_tags Array(String),
        allergens_tags Array(String),
        traces_tags Array(String),
        nutriscore_grade String,
        nutriscore_score Nullable(Float64),
        nova_group Nullable(Float64),
        environmental_score_grade String,
        environmental_score_score Nullable(Float64),
        pnns_groups_1 String,
        pnns_groups_2 String,
        food_groups_tags Array(String),
        nutrient_levels Map(String, String),
        nutriments Map(String, Nullable(Float64)),
        nutrition Tuple(
            no_nutrition_data_on_packaging UInt8,
            aggregated_set Tuple(
                per String,
                preparation String,
                nutrients Map(String, Tuple(value Nullable(Float64), source String)))),
        no_nutrition_data String,
        completeness Nullable(Float64),
        popularity_key Nullable(Float64),
        unique_scans_n Nullable(Float64),
        max_imgid Nullable(Float64),
        states_tags Array(String),
        data_quality_errors_tags Array(String)
    )') AS d,
    d.nutrition.aggregated_set AS agg,
    agg.per IN ('100g', '100ml') AS agg_per_100,
    mapApply((k, v) -> (k, assumeNotNull(v.value)),
             mapFilter((k, v) -> v.value IS NOT NULL AND v.source != 'estimate'
                                 AND k != 'nova-group' AND NOT startsWith(k, 'nutrition-score'),
                       agg.nutrients)) AS agg_stated,
    mapApply((k, v) -> (k, assumeNotNull(v.value)),
             mapFilter((k, v) -> v.value IS NOT NULL AND v.source = 'estimate'
                                 AND k != 'nova-group' AND NOT startsWith(k, 'nutrition-score'),
                       agg.nutrients)) AS agg_estimated,
    mapApply((k, v) -> (substring(k, 1, length(k) - 5), assumeNotNull(v)),
             mapFilter((k, v) -> v IS NOT NULL AND endsWith(k, '_100g') AND position(k, 'estimate') = 0
                                 AND NOT startsWith(k, 'nova-group') AND NOT startsWith(k, 'nutrition-score'),
                       d.nutriments)) AS old_stated,
    if(notEmpty(agg.nutrients), mapFilter((k, v) -> agg_per_100, agg_stated), old_stated) AS n,
    mapFilter((k, v) -> agg_per_100, agg_estimated) AS e
SELECT
    d.code AS code,
    d._id AS id,
    d.product_type AS product_type,
    toDateTime(greatest(ifNull(d.created_t, 0), 0)) AS created,
    toDateTime(greatest(ifNull(d.last_modified_t, 0), 0)) AS last_modified,
    toDateTime(greatest(ifNull(d.last_updated_t, 0), 0)) AS last_updated,
    toDateTime(greatest(ifNull(d.last_image_t, 0), 0)) AS last_image,
    d.creator AS creator,
    d.last_editor AS last_editor,
    toUInt32(ifNull(d.rev, 0)) AS rev,
    d.lang AS lang,
    d.obsolete != '' AS obsolete,
    d.product_name AS product_name,
    d.generic_name AS generic_name,
    d.quantity AS quantity,
    d.product_quantity AS product_quantity,
    d.product_quantity_unit AS product_quantity_unit,
    d.serving_size AS serving_size,
    d.serving_quantity AS serving_quantity,
    d.brands AS brands,
    d.brands_tags AS brands_tags,
    d.brand_owner AS brand_owner,
    d.categories AS categories,
    d.categories_tags AS categories_tags,
    d.labels_tags AS labels_tags,
    d.origins_tags AS origins_tags,
    d.manufacturing_places AS manufacturing_places,
    d.emb_codes_tags AS emb_codes_tags,
    d.stores AS stores,
    d.countries_tags AS countries_tags,
    d.packaging_tags AS packaging_tags,
    d.packaging_materials_tags AS packaging_materials_tags,
    d.ingredients_text AS ingredients_text,
    d.ingredients_lc AS ingredients_lc,
    toUInt16OrNull(toString(d.ingredients_n)) AS ingredients_n,
    d.ingredients_tags AS ingredients_tags,
    d.ingredients_analysis_tags AS ingredients_analysis_tags,
    toUInt16OrNull(toString(d.additives_n)) AS additives_n,
    d.additives_tags AS additives_tags,
    d.allergens_tags AS allergens_tags,
    d.traces_tags AS traces_tags,
    d.nutriscore_grade AS nutriscore_grade,
    toInt16OrNull(toString(d.nutriscore_score)) AS nutriscore_score,
    toUInt8OrNull(toString(d.nova_group)) AS nova_group,
    d.environmental_score_grade AS environmental_score_grade,
    toInt16OrNull(toString(d.environmental_score_score)) AS environmental_score_score,
    d.pnns_groups_1 AS pnns_groups_1,
    d.pnns_groups_2 AS pnns_groups_2,
    d.food_groups_tags AS food_groups_tags,
    d.nutrient_levels AS nutrient_levels,
    if(mapContains(n, 'energy-kcal'), n['energy-kcal'], NULL) AS energy_kcal_100g,
    if(mapContains(n, 'energy'), n['energy'], NULL) AS energy_100g,
    if(mapContains(n, 'fat'), n['fat'], NULL) AS fat_100g,
    if(mapContains(n, 'saturated-fat'), n['saturated-fat'], NULL) AS saturated_fat_100g,
    if(mapContains(n, 'carbohydrates'), n['carbohydrates'], NULL) AS carbohydrates_100g,
    if(mapContains(n, 'sugars'), n['sugars'], NULL) AS sugars_100g,
    if(mapContains(n, 'fiber'), n['fiber'], NULL) AS fiber_100g,
    if(mapContains(n, 'proteins'), n['proteins'], NULL) AS proteins_100g,
    if(mapContains(n, 'salt'), n['salt'], NULL) AS salt_100g,
    if(mapContains(n, 'sodium'), n['sodium'], NULL) AS sodium_100g,
    n AS nutriments,
    e AS nutriments_estimated,
    agg.per AS nutrition_per,
    agg.preparation AS nutrition_preparation,
    d.no_nutrition_data = 'on' OR d.nutrition.no_nutrition_data_on_packaging = 1 AS no_nutrition_data,
    toFloat32(ifNull(d.completeness, 0)) AS completeness,
    toInt64(ifNull(d.popularity_key, 0)) AS popularity_key,
    toUInt32(ifNull(d.unique_scans_n, 0)) AS unique_scans_n,
    toUInt32(ifNull(d.max_imgid, 0)) AS images,
    d.states_tags AS states_tags,
    d.data_quality_errors_tags AS data_quality_errors_tags,
    json AS doc
FROM file('$f', JSONAsString)
EOF
}

# off_run - download if there is a new export, load it, record it.
off_run() {
    local etag lm bytes dir gz staging staged rows codes qid

    # Through a process substitution so that `die` inside off_head cannot end this function
    # silently: an empty ETag has to be caught here, or the ledger gets a row with no identity.
    IFS=$'\t' read -r etag lm bytes < <(off_head)
    [ -n "$etag" ] || die "could not read the export's headers"
    log "export $etag, $(numfmt --to=iec "$bytes" 2>/dev/null || echo "$bytes")B, modified $(date -u -d "@$lm" +%FT%TZ)"
    if off_have "$etag" && [ "${OFF_FORCE:-0}" != 1 ]; then
        log "already loaded; nothing to do"
        return 0
    fi

    # Its own directory, holding nothing but the download; nothing is run from inside it.
    dir="$WORK_DIR/export"
    mkdir -p "$dir"
    gz="$dir/openfoodfacts-products.jsonl.gz"
    # A file left by an earlier run is reused only if it is this export, byte for byte in size.
    if [ -s "$gz" ] && [ "$(stat -c %s "$gz")" != "$bytes" ]; then rm -f "$gz"; fi
    if [ ! -s "$gz" ]; then
        log "downloading"
        wget -q --tries=20 --waitretry=10 --timeout=120 -U "$OFF_UA" -O "$gz.part" "$OFF_URL" \
            || { rm -f "$gz.part"; die "download failed"; }
        mv -f "$gz.part" "$gz"
    fi
    # The S3 object can be replaced while we read it; a size that does not match the HEAD means
    # we got some of one export and some of another, or a truncated body.
    [ "$(stat -c %s "$gz")" = "$bytes" ] || die "downloaded $(stat -c %s "$gz") bytes, expected $bytes"
    # No `gzip -t` here: over ~100 GB of output it took eight single-threaded minutes, and a
    # corrupt or truncated gzip already fails the clickhouse-local read below, which under
    # pipefail ends the run before the swap. The row-count floor catches the rest.

    staging="$(create_staging openfoodfacts_products)"
    log "loading"
    # The number of documents read comes from query_log, not from counting the staging table:
    # background merges on a ReplacingMergeTree start collapsing the repeated ids while the insert
    # is still running, so a count() afterwards already misses some of them (it said 15 where the
    # truth was 46 on 2026-11-26).
    qid="openfoodfacts-$(date -u +%s)-$$"
    INSERT_QUERY_ID="$qid" ch_insert_local "$staging" "$(off_select "$gz")" \
        --max_memory_usage 40000000000 --input_format_parallel_parsing 1
    staged="$(inserted_rows "$qid")"
    # The table is a ReplacingMergeTree on (code, id) and the export repeats a few ids (see the
    # .sql); OPTIMIZE FINAL collapses them. Readers do not query with FINAL, so the swap must not
    # happen until the collapse has - a compaction that stopped at two parts could leave a pair.
    compact_staging "$staging"
    rows="$(ch_query "SELECT count() FROM \`$DB\`.\`$staging\`")"
    [ "$rows" = "$(ch_query "SELECT count() FROM \`$DB\`.\`$staging\` FINAL")" ] \
        || die "staging still holds uncollapsed duplicate ids after compaction; refusing to swap"
    log "$(printf "%'d" "$staged") documents in the export, $(printf "%'d" "$((staged - rows))") stale duplicate ids collapsed"
    codes="$(ch_query "SELECT uniqExact(code) FROM \`$DB\`.\`$staging\`")"
    # The database has grown every year since 2012 and has never lost a large share of its
    # products at once; a load with far fewer is a broken export, not news.
    [ "$rows" -ge "${OFF_MIN_ROWS:-3500000}" ] \
        || die "staging holds only $rows products; refusing to replace the table"
    replace_from_staging openfoodfacts_products "$staging"

    # After the swap. A replace cannot double anything, so a crash between the two costs one
    # repeated download and nothing else.
    ch_query "INSERT INTO \`$DB\`.openfoodfacts_snapshots VALUES
              ('$etag', $lm, $bytes, $rows, $codes, now())"
    rm -f "$gz"
    log "loaded $(printf "%'d" "$rows") products ($(printf "%'d" "$codes") distinct codes) from export $etag"
}
