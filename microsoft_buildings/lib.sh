# Microsoft Global ML Building Footprints.
# https://github.com/microsoft/GlobalMLBuildingFootprints  -  ODbL.
#
# About 1.4 billion building outlines, machine-extracted from imagery, published as 30,344
# gzipped files - one per (region, Bing quadkey) - and indexed by a single dataset-links.csv.
# 117 GB compressed in total, no credentials and no rate limit.
#
# A FILE IS THE UNIT OF WORK, because the whole set is far too large to be all-or-nothing and
# because the index already divides it into pieces that are independently meaningful. Each file
# is fetched, parsed, inserted and recorded in microsoft_buildings_files; a failed file undoes
# its own parts by name and is retried on the next run.
#
# THE FILES ARE NAMED .csv.gz AND ARE NOT CSV. Every line is a GeoJSON Feature. Reading them as
# CSV appears to work - a line with no comma is one field - and produces a table of JSON text,
# which is why the parse below is explicit about it.
#
# THE INDEX IS THE ONLY LIST, and it is dated. dataset-links.csv points at a release directory
# (2026-02-03 at the time of writing) and Microsoft reissues the whole collection rather than
# patching it, so the release is recorded per file and the loader refuses to mix two.

MSB_INDEX="${MSB_INDEX:-https://minedbuildings.z5.web.core.windows.net/global-buildings/dataset-links.csv}"
# One file at a time by default. This is a public Azure static website with no published rate
# limit, but the files are large and the parse is the bottleneck, not the fetch.
MSB_JOBS="${MSB_JOBS:-2}"

# msb_index <dest> - fetch the index of files, once per run.
msb_index() {
    local dest="$1"
    [ -s "$dest" ] || fetch "$MSB_INDEX" "$dest"
    [ -s "$dest" ] || die "could not fetch the file index"
    local head
    head="$(head -1 "$dest" | tr -d '\r')"
    [ "$head" = "Location,QuadKey,Url,Size,UploadDate" ] \
        || die "the index header changed: '$head' - every column below is positional"
    echo "$dest"
}

# msb_release <url> - the dated release directory out of a file URL.
msb_release() {
    sed -nE 's|.*/global-buildings/([0-9]{4}-[0-9]{2}-[0-9]{2})/.*|\1|p' <<<"$1"
}

# msb_loaded_release - the release already in the tables, or empty.
msb_loaded_release() {
    ch_query "SELECT any(\`release\`) FROM \`$DB\`.microsoft_buildings_files FINAL" 2>/dev/null
}

# msb_select <file> <country> <quadkey>
#
# Read line by line as text and pulled apart with JSONExtract, rather than handed to JSONEachRow.
# The geometry is a nested array of coordinate pairs and the properties carry sentinels, so the
# conversion wants to be visible here rather than inferred.
#
# AREA: the Cartesian area of the ring in square degrees, scaled by the length of a degree of
# longitude at this latitude. Equirectangular, which at the size of a building is accurate to
# far better than the tracing error.
#
# HEIGHT AND CONFIDENCE: -1 is the source's "unknown". Mapped to NULL so that an average is an
# average of the buildings that have one.
msb_select() {
    local f="$1" country="$2" quadkey="$3"
    cat <<SQL
WITH
    JSONExtract(line, 'geometry', 'Tuple(type String, coordinates Array(Array(Tuple(Float64, Float64))))') AS geom,
    geom.2 AS rings,
    rings[1] AS ring
SELECT
    '$(printf '%s' "$country" | sed "s/'/\\\\'/g")' AS country,
    '$quadkey' AS quadkey,
    ring::Ring AS footprint,
    (arrayMin(arrayMap(p -> p.2, ring)) + arrayMax(arrayMap(p -> p.2, ring))) / 2 AS lat,
    (arrayMin(arrayMap(p -> p.1, ring)) + arrayMax(arrayMap(p -> p.1, ring))) / 2 AS lon,
    toFloat32(abs(polygonAreaCartesian([ring])) * pow(111320.0, 2) * cos(lat * pi() / 180)) AS area_m2,
    if(JSONExtractFloat(line, 'properties', 'height') <= -1, NULL,
       toFloat32(JSONExtractFloat(line, 'properties', 'height'))) AS height,
    if(JSONExtractFloat(line, 'properties', 'confidence') <= -1, NULL,
       toFloat32(JSONExtractFloat(line, 'properties', 'confidence'))) AS confidence
FROM file('$f', LineAsString)
WHERE line != '' AND length(rings) = 1 AND length(ring) >= 4
SQL
}

# msb_load_file <country> <quadkey> <url>
msb_load_file() {
    local country="$1" quadkey="$2" url="$3"
    local gz dir plain qid rows source_rows bytes multi release
    release="$(msb_release "$url")"
    [ -n "$release" ] || { warn "$country/$quadkey: cannot read a release date out of the URL"; return 1; }

    dir="$WORK_DIR/f-$country-$quadkey"
    rm -rf "$dir"; mkdir -p "$dir"
    gz="$dir/part.csv.gz"; plain="$dir/part.jsonl"

    if ! fetch "$url" "$gz" 2>/dev/null || [ ! -s "$gz" ]; then
        warn "$country/$quadkey: download failed"; rm -rf "$dir"; return 1
    fi
    bytes="$(stat -c%s "$gz")"
    if ! gunzip -c "$gz" > "$plain" 2>/dev/null; then
        warn "$country/$quadkey: not a readable gzip ($bytes bytes)"; rm -rf "$dir"; return 1
    fi
    rm -f "$gz"
    source_rows="$(grep -c . "$plain" || true)"
    if [ "${source_rows:-0}" = 0 ]; then
        warn "$country/$quadkey: the file is empty"; rm -rf "$dir"; return 1
    fi

    # A footprint with a hole would be silently truncated to its outer ring by the SELECT, so it
    # is counted first and the file is refused if there are any. See microsoft_buildings.sql.
    multi="$(grep -c '"coordinates": \[\[\[.*\]\], *\[\[' "$plain" 2>/dev/null || true)"
    multi="${multi:-0}"
    if [ "$multi" != 0 ]; then
        warn "$country/$quadkey: $multi feature(s) have more than one ring, which this schema cannot hold"
        rm -rf "$dir"; return 1
    fi

    qid="msb-$country-$quadkey-$(date -u +%s)"
    if ! INSERT_QUERY_ID="$qid" ch_insert_local microsoft_buildings \
            "$(msb_select "$plain" "$country" "$quadkey")" --max_memory_usage 20000000000; then
        warn "$country/$quadkey: the insert failed"
        drop_parts_of microsoft_buildings "$qid"; rm -rf "$dir"; return 1
    fi
    rows="$(inserted_rows "$qid")"
    rm -rf "$dir"

    # Every line is one building and none are dropped: the WHERE only excludes blanks and
    # malformed rings, and a file containing either is a file worth failing on.
    if [ "${rows:-0}" != "$source_rows" ]; then
        warn "$country/$quadkey: the file holds $source_rows buildings but $rows were inserted; undoing"
        drop_parts_of microsoft_buildings "$qid"
        return 1
    fi

    ch_query "INSERT INTO \`$DB\`.microsoft_buildings_files
              (country, quadkey, \`release\`, url, bytes, source_rows, rows_loaded, multi_ring, loaded_at)
              VALUES ('$country', '$quadkey', '$release', '$url', $bytes, $source_rows, $rows, 0, now())" >/dev/null
    log "$country/$quadkey: $(printf "%'d" "$rows") buildings"
}

# msb_guard_release <index> - refuse to mix two releases.
msb_guard_release() {
    local have want
    have="$(msb_loaded_release)"
    want="$(msb_release "$(awk -F, 'NR==2{print $3}' "$1")")"
    [ -n "$have" ] && [ -n "$want" ] && [ "$have" != "$want" ] || return 0
    die "the tables hold release $have and the index now points at $want.
  Microsoft reissues the whole collection rather than patching it, so these cannot be mixed -
  two vintages of the same city would sit on top of each other. To move to $want:
      clickhouse-client -q \"TRUNCATE TABLE \\\`$DB\\\`.microsoft_buildings\"
      clickhouse-client -q \"TRUNCATE TABLE \\\`$DB\\\`.microsoft_buildings_files\"
  then run populate again."
}
