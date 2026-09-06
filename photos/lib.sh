# Geotagged Flickr photos, from https://huggingface.co/datasets/bigdata-pw/Flickr (ODC-By v1.0).
#
# The repository is gated: every Hugging Face endpoint answers 401 without credentials, including the
# datasets server ("private or gated"). So this needs HF_TOKEN - a token from an account that has
# accepted the dataset's terms - and, for the same reason, the loader below has never been run.
PHOTOS_REPO="${PHOTOS_REPO:-bigdata-pw/Flickr}"
PHOTOS_HF_API="https://huggingface.co/api/datasets"
PHOTOS_HF_RESOLVE="https://huggingface.co/datasets"

photos_require_token() {
    [ -n "${HF_TOKEN:-}" ] || die "HF_TOKEN is required: $PHOTOS_REPO is gated, so the files can only be
    downloaded by an account that has accepted its terms (huggingface.co/settings/tokens)"
}

# photos_files -> one Parquet path per line, discovered from the repository rather than hardcoded,
# because the file layout is not documented and cannot be checked without access.
photos_files() {
    photos_require_token
    curl -fsS --max-time 300 -H "Authorization: Bearer $HF_TOKEN" \
        "$PHOTOS_HF_API/$PHOTOS_REPO/tree/main?recursive=1&expand=1" \
        | jq -r '.[] | select(.type == "file") | .path' | grep -E '\.parquet$' | sort
}

# photos_load: streams every Parquet file into the table, a batch at a time.
# Columns are selected by name, so extra columns in the source are ignored and a missing one is an
# error naming itself rather than a silently shifted schema.
photos_load() {
    photos_require_token
    local files batch=() f s n=0
    mapfile -t files < <(photos_files)
    [ ${#files[@]} -gt 0 ] || die "no Parquet files found in $PHOTOS_REPO"
    log "${#files[@]} files in $PHOTOS_REPO"
    s="$(create_staging photos)"
    for f in "${files[@]}"; do
        ch_query "INSERT INTO \`$DB\`.\`$s\` $(photos_select "$f") SETTINGS $GEO_LOAD_SETTINGS"
        n=$((n + 1))
        [ $((n % 20)) -ne 0 ] || log "$n/${#files[@]} files"
    done
    replace_from_staging photos "$s"
}

photos_select() {
    local f="$1"
    cat <<SQL
SELECT
    id::String AS id, owner::String AS owner,
    $(for s in sq q t s n w m z c l h k 3k 4k 5k 6k o; do
          printf "url_%s::String AS url_%s, toUInt32(width_%s) AS width_%s, toUInt32(height_%s) AS height_%s, " "$s" "$s" "$s" "$s" "$s" "$s"
      done)
    title::String AS title, description::String AS description,
    tags::Array(String) AS tags, machine_tags AS machine_tags, sizes::Array(String) AS sizes,
    toFloat32(lat) AS lat, toFloat32(lon) AS lon, toUInt16(accuracy) AS accuracy,
    place_id::String AS place_id, datetaken::DateTime AS datetaken,
    toUInt32(count_views) AS count_views, toUInt32(count_faves) AS count_faves,
    toUInt32(count_comments) AS count_comments, toUInt8(license) AS license,
    toUInt16(rotation) AS rotation, originalformat::String AS originalformat,
    toUInt8(content_type) AS content_type, media::String AS media
FROM url('$PHOTOS_HF_RESOLVE/$PHOTOS_REPO/resolve/main/$f', 'Parquet',
         headers('Authorization' = 'Bearer $HF_TOKEN'))
WHERE lat IS NOT NULL AND lon IS NOT NULL
  AND lat > -85.0511 AND lat < 85.0511 AND lon >= -180 AND lon <= 180
SQL
}
