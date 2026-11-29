# OpenSanctions - sanctions lists, politically exposed persons, criminal watchlists and the
# companies around them, merged from ~500 sources into one deduplicated graph.
#
# https://www.opensanctions.org - CC BY-NC 4.0: "The data is licensed under the terms of
# Creative Commons 4.0 Attribution NonCommercial" (footer of every page, linking
# https://creativecommons.org/licenses/by-nc/4.0/). Businesses need a commercial licence from
# OpenSanctions to use it; this collection redistributes it under the same terms, and the licence
# text is in opensanctions/LICENSE-opensanctions.txt.
#
# The `default` collection - everything OpenSanctions considers fit for screening or
# investigation - is rebuilt by OpenSanctions several times a day and published as versioned
# artifacts. Its index.json names the version, the entity and target counts, and every export
# with its SHA-1:
#
#   statements.csv      9.5 GB   38 M rows, one per (entity, property, value, source dataset)
#   entities.ftm.json   2.6 GB   3.9 M lines, one merged FollowTheMoney entity per line
#
# and datasets/latest/index.json is the catalogue of every source dataset and collection. Each
# build downloads the two exports of one version by their versioned URLs (so the pair is always
# consistent with each other and with the index), checks the SHA-1s, and rebuilds the three
# tables through staging tables. A replace cannot double anything.
#
# History: OpenSanctions keeps dated archives (data.opensanctions.org/datasets/<date>/...) but
# they answer 403 - they are for licensed customers. What history there is lives in the
# statements: first_seen is when the pipeline first saw that value on that entity (tracked
# since July 2021, with earlier dates carried over from older sources) and last_seen when it last
# did. A statement that stops being seen is dropped from the export, so removals are not in it.
#
# Traps, each handled here:
#   - statements.csv quotes every field and values hold commas and newlines; it is read as CSV,
#     by position, after the header has been checked against the fourteen expected names.
#   - The exports of a version are immutable, but `latest` moves several times a day. Only the
#     versioned URLs from one index are used, never the `latest/` aliases of the files.
#   - Dates are second-resolution ISO timestamps, back to 2018-03-08 (first_seen) - DateTime.

OS_INDEX="${OS_INDEX:-https://data.opensanctions.org/datasets/latest/default/index.json}"
OS_CATALOGUE="${OS_CATALOGUE:-https://data.opensanctions.org/datasets/latest/index.json}"
OS_UA="${OS_UA:-ClickHouse public datasets (datasets@clickhouse.com)}"
OS_STATEMENTS_HEADER='"canonical_id","entity_id","prop","prop_type","schema","value","dataset","origin","lang","original_value","external","first_seen","last_seen","id"'

# -L: datasets/latest/... answers 307 to the versioned artifacts/<collection>/<version>/ path (seen
# 2026-11-29; it served directly the day before). Without it curl writes the empty redirect body
# with exit 0 and the JSON parse is the first thing to notice.
os_curl() { curl -fsSL --retry 5 --retry-delay 10 -A "$OS_UA" "$@"; }

# os_index <file> - fetch the default collection's index and print
# "<version>\t<entity_count>\t<target_count>\t<statements url>\t<sha1>\t<bytes>\t<entities url>\t<sha1>\t<bytes>"
os_index() {
    os_curl --max-time 300 -o "$1" "$OS_INDEX" || return 1
    python3 -I -c '
import json, sys
d = json.load(open(sys.argv[1]))
if d.get("result") != "success":
    sys.exit("the index reports result=%r" % d.get("result"))
res = {r["name"]: r for r in d["resources"]}
out = [d["version"], int(d["entity_count"]), int(d["target_count"])]
for name in ("statements.csv", "entities.ftm.json"):
    r = res.get(name)
    if not r:
        sys.exit("no %s in the index" % name)
    if d["version"] not in r["url"]:
        sys.exit("%s is not the versioned file: %s" % (name, r["url"]))
    out += [r["url"], r["checksum"], int(r["size"])]
print("\t".join(map(str, out)))
' "$1"
}

# os_download <url> <dest> <sha1> <bytes> - whole and verified, or fails
os_download() {
    local url="$1" dest="$2" sha="$3" size="$4"
    if [ -s "$dest" ] && [ "$(stat -c %s "$dest")" = "$size" ] && [ "$(sha1sum "$dest" | cut -d' ' -f1)" = "$sha" ]; then
        return 0
    fi
    rm -f "$dest" "$dest.part"
    os_curl --max-time 7200 -o "$dest.part" "$url" || { rm -f "$dest.part"; return 1; }
    [ "$(stat -c %s "$dest.part")" = "$size" ] \
        || { warn "$(basename "$dest"): $(stat -c %s "$dest.part") bytes, the index says $size"; rm -f "$dest.part"; return 1; }
    [ "$(sha1sum "$dest.part" | cut -d' ' -f1)" = "$sha" ] \
        || { warn "$(basename "$dest"): SHA-1 does not match the index"; rm -f "$dest.part"; return 1; }
    mv "$dest.part" "$dest"
}

os_statements_select() {
    cat <<SQL
SELECT
    c1 AS canonical_id,
    c2 AS entity_id,
    c3 AS prop,
    c4 AS prop_type,
    c5 AS schema,
    c6 AS value,
    c7 AS dataset,
    c8 AS origin,
    c9 AS lang,
    c10 AS original_value,
    c11 = 't' AS external,
    parseDateTimeBestEffort(c12, 'UTC') AS first_seen,
    parseDateTimeBestEffort(c13, 'UTC') AS last_seen,
    c14 AS id
FROM file('$1', CSV, 'c1 String, c2 String, c3 String, c4 String, c5 String, c6 String, c7 String,
    c8 String, c9 String, c10 String, c11 String, c12 String, c13 String, c14 String')
SETTINGS input_format_csv_skip_first_lines = 1
SQL
}

os_entities_select() {
    cat <<SQL
SELECT
    JSONExtractString(line, 'id') AS id,
    JSONExtractString(line, 'schema') AS schema,
    JSONExtractString(line, 'caption') AS caption,
    JSONExtractBool(line, 'target') AS target,
    JSONExtract(line, 'datasets', 'Array(String)') AS datasets,
    JSONExtract(line, 'referents', 'Array(String)') AS referents,
    JSONExtract(line, 'origin', 'Array(String)') AS origins,
    parseDateTimeBestEffort(JSONExtractString(line, 'first_seen'), 'UTC') AS first_seen,
    parseDateTimeBestEffort(JSONExtractString(line, 'last_seen'), 'UTC') AS last_seen,
    parseDateTimeBestEffort(JSONExtractString(line, 'last_change'), 'UTC') AS last_change,
    JSONExtract(line, 'properties', 'Map(String, Array(String))') AS properties
FROM file('$1', LineAsString, 'line String')
SQL
}

# os_datasets_select <catalogue json> <version> - one row per source dataset and collection
os_datasets_select() {
    cat <<SQL
SELECT
    JSONExtractString(d, 'name') AS name,
    JSONExtractString(d, 'type') AS type,
    JSONExtractString(d, 'title') AS title,
    trimBoth(JSONExtractString(d, 'summary')) AS summary,
    trimBoth(JSONExtractString(d, 'description')) AS description,
    JSONExtractString(d, 'url') AS url,
    JSONExtractString(d, 'publisher', 'name') AS publisher,
    JSONExtractString(d, 'publisher', 'name_en') AS publisher_name_en,
    JSONExtractString(d, 'publisher', 'acronym') AS publisher_acronym,
    JSONExtractString(d, 'publisher', 'url') AS publisher_url,
    upper(JSONExtractString(d, 'publisher', 'country')) AS publisher_country,
    JSONExtractBool(d, 'publisher', 'official') AS publisher_official,
    JSONExtractString(d, 'data', 'url') AS source_url,
    JSONExtractString(d, 'data', 'format') AS source_format,
    JSONExtract(d, 'tags', 'Array(String)') AS tags,
    JSONExtract(d, 'collections', 'Array(String)') AS collections,
    JSONExtract(d, 'datasets', 'Array(String)') AS datasets,
    toDate32OrNull(JSONExtractString(d, 'coverage', 'start')) AS coverage_start,
    toDate32OrNull(JSONExtractString(d, 'coverage', 'end')) AS coverage_end,
    JSONExtractString(d, 'coverage', 'frequency') AS coverage_frequency,
    arrayMap(x -> upper(x), JSONExtract(d, 'coverage', 'countries', 'Array(String)')) AS coverage_countries,
    toUInt64OrZero(JSONExtractRaw(d, 'entity_count')) AS entity_count,
    toUInt64OrZero(JSONExtractRaw(d, 'target_count')) AS target_count,
    toUInt64OrZero(JSONExtractRaw(d, 'thing_count')) AS thing_count,
    parseDateTimeBestEffortOrNull(nullIf(JSONExtractString(d, 'updated_at'), ''), 'UTC') AS updated_at,
    parseDateTimeBestEffortOrNull(nullIf(JSONExtractString(d, 'last_change'), ''), 'UTC') AS last_change,
    JSONExtractString(d, 'version') AS version,
    JSONExtractString(d, 'result') AS result,
    toUInt32OrZero(JSONExtractRaw(d, 'issue_count')) AS issue_count,
    JSONExtractBool(d, 'deprecated') AS deprecated,
    JSONExtractBool(d, 'hidden') AS hidden,
    JSONExtractBool(d, 'disabled') AS disabled,
    '$2' AS build_version
FROM file('$1', JSONAsString, 'json String')
ARRAY JOIN JSONExtractArrayRaw(json, 'datasets') AS d
SQL
}

# os_build <table> <sql> -> rows staged and swapped in
os_build() {
    local table="$1" sql="$2" qid staging rows staged
    qid="opensanctions-$table-$(date -u +%Y%m%d%H%M%S)"
    staging="$(create_staging "$table")"
    INSERT_QUERY_ID="$qid" ch_insert_local "$staging" "$sql" \
        || { ch_query "DROP TABLE IF EXISTS \`$DB\`.\`$staging\`"; die "$table: the insert failed"; }
    staged="$(inserted_rows "$qid")"
    rows="$(ch_query "SELECT count() FROM \`$DB\`.\`$staging\`")"
    [ "$rows" = "$staged" ] || die "$table: staged $rows rows but the insert reports $staged"
    printf '%s\n' "$staging"
}

# os_run [force] - rebuild everything when the default collection has a new version
os_run() {
    local force="${1:-0}" src="$WORK_DIR/src" idx version ecount tcount surl ssha ssize eurl esha esize \
          last st en ds n srows erows drows uniq targets
    mkdir -p "$src"
    idx="$(os_index "$WORK_DIR/index.json")" || die "could not read $OS_INDEX"
    IFS=$'\t' read -r version ecount tcount surl ssha ssize eurl esha esize <<<"$idx"
    last="$(ch_query "SELECT argMax(version, loaded_at) FROM \`$DB\`.opensanctions_builds")"
    if [ "$force" != 1 ] && [ "$last" = "$version" ]; then
        log "version $version is already loaded"
        return 0
    fi
    # 3,934,374 entities and 1,254,209 targets on 2026-11-28; the collection has only grown.
    [ "$ecount" -ge "${OS_MIN_ENTITIES:-3500000}" ] || die "the index states only $ecount entities"

    log "version $version: $(printf "%'d" "$ecount") entities, $(printf "%'d" "$tcount") targets"
    os_curl --max-time 300 -o "$WORK_DIR/catalogue.json.part" "$OS_CATALOGUE" || die "could not read $OS_CATALOGUE"
    mv "$WORK_DIR/catalogue.json.part" "$WORK_DIR/catalogue.json"
    # Older versions' files go first: two versions side by side is 24 GB.
    find "$src" -type f ! -name "$version-*" -delete
    os_download "$surl" "$src/$version-statements.csv" "$ssha" "$ssize" || die "statements.csv: download failed"
    os_download "$eurl" "$src/$version-entities.ftm.json" "$esha" "$esize" || die "entities.ftm.json: download failed"
    [ "$(head -c 4096 "$src/$version-statements.csv" | head -n 1 | tr -d '\r')" = "$OS_STATEMENTS_HEADER" ] \
        || die "statements.csv: unexpected header: $(head -c 4096 "$src/$version-statements.csv" | head -n 1)"

    # All three staged and checked before any is swapped, so the tables move together.
    st="$(os_build opensanctions_statements "$(os_statements_select "$src/$version-statements.csv")")"
    en="$(os_build opensanctions_entities "$(os_entities_select "$src/$version-entities.ftm.json")")"
    ds="$(os_build opensanctions_datasets "$(os_datasets_select "$WORK_DIR/catalogue.json" "$version")")"
    srows="$(ch_query "SELECT count() FROM \`$DB\`.\`$st\`")"
    erows="$(ch_query "SELECT count() FROM \`$DB\`.\`$en\`")"
    drows="$(ch_query "SELECT count() FROM \`$DB\`.\`$ds\`")"
    # Against the index's own numbers: the entity export holds exactly entity_count entities and
    # target_count targets, and the statements describe exactly those entities.
    [ "$erows" = "$ecount" ] || die "staged $erows entities, the index says $ecount"
    targets="$(ch_query "SELECT countIf(target) FROM \`$DB\`.\`$en\`")"
    [ "$targets" = "$tcount" ] || die "staged $targets targets, the index says $tcount"
    uniq="$(ch_query "SELECT uniqExact(canonical_id) FROM \`$DB\`.\`$st\`")"
    [ "$uniq" = "$ecount" ] || die "the statements describe $uniq entities, the index says $ecount"
    [ "$drows" -ge "${OS_MIN_DATASETS:-400}" ] || die "the catalogue lists only $drows datasets"
    n="$(ch_query "SELECT count() FROM (SELECT DISTINCT dataset FROM \`$DB\`.\`$st\`)
                   WHERE dataset NOT IN (SELECT name FROM \`$DB\`.\`$ds\`)")"
    [ "$n" = 0 ] || die "$n source dataset(s) in the statements are not in the catalogue"

    replace_from_staging opensanctions_statements "$st"
    replace_from_staging opensanctions_entities "$en"
    replace_from_staging opensanctions_datasets "$ds"
    # After the swaps: a crash before this line costs a repeated build, never a double count.
    printf '%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\n' "$version" "$ecount" "$tcount" "$srows" "$erows" "$drows" \
        "$ssize" "$esize" "$(date -u '+%F %T')" \
    | ch --query "INSERT INTO \`$DB\`.opensanctions_builds
                  (version, stated_entities, stated_targets, statements, entities, datasets,
                   statements_bytes, entities_bytes, loaded_at) FORMAT TabSeparated"
    find "$src" -type f -delete
    log "loaded $version: $(printf "%'d" "$srows") statements about $(printf "%'d" "$erows") entities from $drows datasets"
}
