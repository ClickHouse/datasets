# Open Library: https://openlibrary.org/developers/dumps
#
# The Internet Archive's open catalogue of books publishes its whole database as a monthly dump,
# one archive.org item per month (`ol_dump_<YYYY-MM-DD>`), and https://openlibrary.org/data/
# ol_dump_<kind>_latest.txt.gz redirects to the newest. The data is CC0.
#
# One item holds a combined file (everything, 18 GB) and one file per kind. The per-kind files
# partition the combined one exactly - authors, editions, works, redirects, deletes, lists and
# `other` for the remaining record types - so the combined file is never downloaded. The item
# also carries four files that are not in the combined one: ratings, the reading log, the cover
# image metadata, and the Wikidata entities Open Library has linked to.
#
# Every kind is a full snapshot, so every table is replaced whole from its file, through a
# staging table; nothing is appended. openlibrary_snapshots records which dump each table came
# from and is written after the swap, so a run that dies part-way resumes at the first table not
# yet swapped, and a crash between swap and ledger costs a repeated download, never a double.
#
# Downloads come from the item's own US nodes (archive.org's /download redirect from this host
# picks EU nodes that do not answer) with aria2c at eight connections, ~100 MB/s against ~3 MB/s
# for one. See archive-org download notes in textusenet/lib.sh.

OL_UA="ClickHouse-datasets/1.0 (+https://github.com/ClickHouse/datasets)"
# Every kind, in load order: the small ones first, so a fresh run has most tables in minutes.
OL_KINDS="${OL_KINDS:-ratings reading-log covers_metadata redirects deletes lists other wikidata authors works editions}"

# ol_table <kind> -> the table that kind is loaded into
ol_table() {
    case "$1" in
        reading-log)     echo openlibrary_reading_log ;;
        covers_metadata) echo openlibrary_covers ;;
        *)               echo "openlibrary_$1" ;;
    esac
}

# ol_latest -> the date of the newest dump, YYYY-MM-DD, from where _latest redirects to
ol_latest() {
    local loc
    loc="$(curl -fsSI --max-time 120 -A "$OL_UA" https://openlibrary.org/data/ol_dump_latest.txt.gz \
           | tr -d '\r' | sed -n 's/^[Ll]ocation: *//p' | head -1)"
    grep -oE 'ol_dump_[0-9]{4}-[0-9]{2}-[0-9]{2}' <<<"$loc" | head -1 | sed 's/^ol_dump_//'
}

# ol_item_files <date> -> "<server>\t<dir>" on the first line, then "<file>\t<bytes>" per file
ol_item_files() {
    curl -fsS --max-time 120 --retry 5 --retry-all-errors -A "$OL_UA" "https://archive.org/metadata/ol_dump_$1" \
        | python3 -I -c '
import json, sys
d = json.load(sys.stdin)
servers = d.get("workable_servers") or [d.get("d1"), d.get("d2")]
print(" ".join(s for s in servers if s) + "\t" + d["dir"])
for f in d["files"]:
    if f["name"].endswith(".txt.gz"):
        print(f["name"] + "\t" + str(f.get("size", 0)))'
}

# ol_download <servers> <dir> <file> <bytes> <dest dir> - until the file is the size archive.org states
ol_download() {
    local servers="$1" dir="$2" f="$3" bytes="$4" dest="$5" s tries=0
    mkdir -p "$dest"
    while :; do
        if [ -s "$dest/$f" ] && [ ! -e "$dest/$f.aria2" ] && [ "$(stat -c %s "$dest/$f")" = "$bytes" ]; then
            return 0
        fi
        for s in $servers; do
            aria2c -q -x 8 -s 8 -k 16M --continue=true --max-tries=10 --retry-wait=10 \
                   --connect-timeout=30 --timeout=120 --lowest-speed-limit=2K \
                   -U "$OL_UA" -d "$dest" -o "$f" "https://$s$dir/$f" && break
        done
        tries=$((tries + 1))
        [ "$tries" -lt 5 ] || die "$f: could not download it whole ($(stat -c %s "$dest/$f" 2>/dev/null || echo 0) of $bytes bytes)"
        sleep 30
    done
}

# The record files: type, key, revision, last_modified, JSON. TSVRaw because the JSON column is
# not TSV-escaped - Open Library writes json.dumps output, which has no raw tabs or newlines, and
# a TSV reader would turn the JSON's own `\n` and `\"` escapes into something that is not JSON.
OL_RECORD_STRUCTURE="type String, key String, revision UInt32, last_modified String, json String"

# A text value Open Library stores either as a string or as {"type": "/type/text", "value": ...}.
ol_text() { echo "if(JSONType(json, '$1') = 'Object', JSONExtractString(json, '$1', 'value'), JSONExtractString(json, '$1'))"; }
# created is {"type": "/type/datetime", "value": "2008-04-30T09:38:13.731961"}; absent on a
# third of the authors, which were imported before Open Library recorded it.
OL_CREATED="parseDateTime64BestEffortOrNull(JSONExtractString(json, 'created', 'value'), 6)"
OL_MODIFIED="parseDateTime64BestEffort(last_modified, 6)"

# ol_select <kind> <file> -> the clickhouse-local SELECT that turns a file into its table's rows
#
# Each document is parsed once, into a named Tuple, rather than once per column. JSONExtract
# matches tuple fields by name and gives a missing field its default, and a field whose JSON type
# does not fit (a string where an array was expected) its default too - so the fields that come
# in two shapes are read separately, with ol_text.
ol_select() {
    local kind="$1" f="$2"
    case "$kind" in
    editions) cat <<EOF
WITH JSONExtract(json, 'Tuple(
        title String, subtitle String, full_title String, by_statement String, edition_name String,
        authors Array(Tuple(key String)), works Array(Tuple(key String)),
        contributions Array(String), publishers Array(String), publish_places Array(String),
        publish_country String, publish_date String, number_of_pages Nullable(Int64),
        pagination String, physical_format String, languages Array(Tuple(key String)),
        subjects Array(String), series Array(String),
        isbn_10 Array(String), isbn_13 Array(String), lccn Array(String), oclc_numbers Array(String),
        lc_classifications Array(String), dewey_decimal_class Array(String),
        identifiers Map(String, Array(String)), covers Array(Int64), ocaid String,
        source_records Array(String))') AS d
SELECT
    key, revision, $OL_CREATED AS created, $OL_MODIFIED AS modified,
    d.title AS title, d.subtitle AS subtitle, d.full_title AS full_title,
    d.by_statement AS by_statement, d.edition_name AS edition_name,
    arrayMap(x -> x.key, d.authors) AS authors,
    arrayMap(x -> x.key, d.works) AS works,
    d.contributions AS contributions, d.publishers AS publishers,
    d.publish_places AS publish_places, d.publish_country AS publish_country,
    d.publish_date AS publish_date,
    toUInt16OrNull(extract(d.publish_date, '\\\\b(1[0-9]{3}|20[0-9]{2})\\\\b')) AS publish_year,
    if(d.number_of_pages BETWEEN 1 AND 4294967295, toUInt32(d.number_of_pages), NULL) AS number_of_pages,
    d.pagination AS pagination, d.physical_format AS physical_format,
    arrayMap(x -> replaceOne(x.key, '/languages/', ''), d.languages) AS languages,
    d.subjects AS subjects, d.series AS series,
    d.isbn_10 AS isbn_10, d.isbn_13 AS isbn_13, d.lccn AS lccn, d.oclc_numbers AS oclc_numbers,
    d.lc_classifications AS lc_classifications, d.dewey_decimal_class AS dewey_decimal_class,
    d.identifiers AS identifiers, d.covers AS covers, d.ocaid AS ocaid,
    d.source_records AS source_records,
    $(ol_text description) AS description,
    $(ol_text notes) AS notes,
    json AS doc
FROM file('$f', TSVRaw, '$OL_RECORD_STRUCTURE')
EOF
    ;;
    works) cat <<EOF
WITH JSONExtract(json, 'Tuple(
        title String, subtitle String, subjects Array(String), subject_places Array(String),
        subject_people Array(String), subject_times Array(String), first_publish_date String,
        covers Array(Int64), lc_classifications Array(String), dewey_number Array(String))') AS d
SELECT
    key, revision, $OL_CREATED AS created, $OL_MODIFIED AS modified,
    d.title AS title, d.subtitle AS subtitle,
    -- {"author": {"key": ...}, "type": ...}; "type" is an object in some records and a string in
    -- others, which is why this is not part of the tuple above.
    arrayFilter(x -> x != '', arrayMap(x -> JSONExtractString(x, 'author', 'key'),
                                       JSONExtractArrayRaw(json, 'authors'))) AS authors,
    d.subjects AS subjects, d.subject_places AS subject_places,
    d.subject_people AS subject_people, d.subject_times AS subject_times,
    d.first_publish_date AS first_publish_date,
    toUInt16OrNull(extract(d.first_publish_date, '\\\\b(1[0-9]{3}|20[0-9]{2})\\\\b')) AS first_publish_year,
    $(ol_text description) AS description,
    $(ol_text first_sentence) AS first_sentence,
    d.covers AS covers, d.lc_classifications AS lc_classifications, d.dewey_number AS dewey_number,
    json AS doc
FROM file('$f', TSVRaw, '$OL_RECORD_STRUCTURE')
EOF
    ;;
    authors) cat <<EOF
WITH JSONExtract(json, 'Tuple(
        name String, personal_name String, fuller_name String, alternate_names Array(String),
        title String, birth_date String, death_date String, date String, entity_type String,
        remote_ids Map(String, String), photos Array(Int64), source_records Array(String))') AS d
SELECT
    key, revision, $OL_CREATED AS created, $OL_MODIFIED AS modified,
    d.name AS name, d.personal_name AS personal_name, d.fuller_name AS fuller_name,
    d.alternate_names AS alternate_names, d.title AS title,
    d.birth_date AS birth_date, d.death_date AS death_date, d.date AS date,
    d.entity_type AS entity_type,
    $(ol_text bio) AS bio,
    d.remote_ids AS remote_ids, d.photos AS photos, d.source_records AS source_records,
    json AS doc
FROM file('$f', TSVRaw, '$OL_RECORD_STRUCTURE')
EOF
    ;;
    redirects) cat <<EOF
SELECT key, JSONExtractString(json, 'location') AS location, revision,
       $OL_CREATED AS created, $OL_MODIFIED AS modified
FROM file('$f', TSVRaw, '$OL_RECORD_STRUCTURE')
EOF
    ;;
    deletes) cat <<EOF
SELECT key, revision, $OL_CREATED AS created, $OL_MODIFIED AS modified
FROM file('$f', TSVRaw, '$OL_RECORD_STRUCTURE')
EOF
    ;;
    lists) cat <<EOF
SELECT
    key,
    -- /people/<username>/lists/OL...L; the few lists outside /people/ have no owner.
    extract(key, '^(/people/[^/]+)/') AS owner,
    JSONExtractString(json, 'name') AS name,
    $(ol_text description) AS description,
    -- A seed is {"key": "/works/..."} for a book, an author or an edition, and a bare string
    -- for a subject ("subject:fiction"). A seed with a note attached is
    -- {"thing": {"key": ...}, "notes": ...}; the notes stay in doc.
    arrayMap(x -> multiIf(JSONType(x) != 'Object', JSONExtractString(x),
                          JSONHas(x, 'key'), JSONExtractString(x, 'key'),
                          JSONExtractString(x, 'thing', 'key')),
             JSONExtractArrayRaw(json, 'seeds')) AS seeds,
    revision, $OL_CREATED AS created, $OL_MODIFIED AS modified,
    json AS doc
FROM file('$f', TSVRaw, '$OL_RECORD_STRUCTURE')
EOF
    ;;
    other) cat <<EOF
SELECT type, key, revision, $OL_CREATED AS created, $OL_MODIFIED AS modified, json AS doc
FROM file('$f', TSVRaw, '$OL_RECORD_STRUCTURE')
EOF
    ;;
    ratings) cat <<EOF
SELECT work, edition, rating, date
FROM file('$f', TSV, 'work String, edition Nullable(String), rating UInt8, date Date')
EOF
    ;;
    reading-log) cat <<EOF
SELECT work, edition, shelf, date
FROM file('$f', TSV, 'work String, edition Nullable(String), shelf String, date Date')
EOF
    ;;
    covers_metadata) cat <<EOF
SELECT id, width, height, date
FROM file('$f', TSV, 'id UInt64, width UInt32, height UInt32, date Date')
EOF
    ;;
    wikidata) cat <<EOF
SELECT qid, updated, doc
FROM file('$f', CustomSeparated, 'qid String, doc String, updated DateTime64(6)')
SETTINGS format_custom_escaping_rule = 'CSV', format_custom_field_delimiter = '\t'
EOF
    ;;
    *) die "unknown kind: $kind" ;;
    esac
}

# ol_loaded <date> <kind> -> 0 if that kind of that dump is already in its table
ol_loaded() {
    [ "$(ch_query "SELECT count() FROM \`$DB\`.openlibrary_snapshots FINAL
                   WHERE dump = '$1' AND file = '$2'")" != 0 ]
}

# ol_load_kind <date> <servers> <dir> <kind> <file> <bytes>
ol_load_kind() {
    local date="$1" servers="$2" dir="$3" kind="$4" f="$5" bytes="$6"
    local t staging qid read rows prev floor
    t="$(ol_table "$kind")"
    log "$kind: downloading $f ($(numfmt --to=iec "$bytes")B)"
    ol_download "$servers" "$dir" "$f" "$bytes" "$WORK_DIR/dump"
    staging="$(create_staging "$t")"
    qid="openlibrary-$date-$kind-$(date -u +%s)"
    log "$kind: loading into $staging"
    # Wide string rows (an edition's document is up to a few hundred KB); smaller blocks keep the
    # insert's memory bounded on a writer whose memory is shared with every other load.
    local CH_INSERT_ARGS=(--max_insert_block_size 200000 --min_insert_block_size_rows 200000 --min_insert_block_size_bytes 268435456)
    INSERT_QUERY_ID="$qid" ch_insert_local "$staging" "$(ol_select "$kind" "$WORK_DIR/dump/$f")" \
        --max_memory_usage 30000000000 --input_format_parallel_parsing 1
    read="$(inserted_rows "$qid")"
    rows="$(table_rows "$staging")"
    [ "$rows" = "$read" ] || die "$kind: query_log says $read rows were inserted, staging holds $rows"
    # The catalogue only grows; a dump with far fewer rows than the table it replaces is a broken
    # file, not news. 90% leaves room for a purge of spam or of deleted records.
    prev="$(table_rows "$t")"
    floor="$(( prev * 9 / 10 ))"
    [ "$rows" -ge "$floor" ] || [ "${OL_FORCE_SHRINK:-0}" = 1 ] \
        || die "$kind: $rows rows against $prev in the table; refusing to replace it (OL_FORCE_SHRINK=1 to override)"
    replace_from_staging "$t" "$staging"
    ch_query "INSERT INTO \`$DB\`.openlibrary_snapshots VALUES ('$date', '$kind', $bytes, $rows, now())"
    rm -f "$WORK_DIR/dump/$f"
    log "$kind: $(printf "%'d" "$rows") rows from the $date dump"
}

# ol_run - loads every kind of the newest dump that is not loaded yet
ol_run() {
    local date head servers dir kind f bytes files
    date="${OL_DUMP:-$(ol_latest)}"
    [ -n "$date" ] || die "could not find the newest dump"
    files="$(ol_item_files "$date")" || die "could not read the file list of ol_dump_$date"
    IFS=$'\t' read -r servers dir <<<"$(head -1 <<<"$files")"
    [ -n "$servers" ] && [ -n "$dir" ] || die "ol_dump_$date: no servers in its metadata"
    log "dump $date on $servers"
    for kind in $OL_KINDS; do
        if ol_loaded "$date" "$kind"; then
            log "$kind: already loaded from $date"
            continue
        fi
        f="ol_dump_${kind}_$date.txt.gz"
        bytes="$(awk -F'\t' -v f="$f" '$1 == f {print $2}' <<<"$files")"
        [ -n "$bytes" ] && [ "$bytes" -gt 0 ] || die "ol_dump_$date has no $f"
        ol_load_kind "$date" "$servers" "$dir" "$kind" "$f" "$bytes"
    done
    rm -rf "$WORK_DIR/dump"
}
