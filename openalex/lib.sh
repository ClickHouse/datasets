# OpenAlex: OurResearch's open catalogue of the scholarly record, as the quarterly S3 snapshot.
# https://help.openalex.org/access/snapshot/
#
# Anonymous, no credentials, no requester-pays: s3://openalex/data/parquet/ holds one directory per
# entity, partitioned by updated_date, with a manifest.json listing every file, its byte count and
# its record count. There is a jsonl/ copy of the same data; the Parquet one is taken because
# ClickHouse reads it column by column, which is the whole economics of this loader - see below.
#
# Measured from the 2026-10-14 release manifest:
#
#   works        464,765,485 records   744.04 GB   1,898 files
#   authors      101,066,311            50.68 GB     517 files
#   awards        17,927,707             5.46 GB     230 files
#   keywords       1,881,723             0.44 GB
#   sources          268,629             0.16 GB     136 files
#   institutions     143,455             0.09 GB      83 files
#   funders           41,799                           89 files
#   publishers        10,713                           94 files
#   topics             4,516                            6 files
#   ... plus a dozen reference tables of a few hundred rows each
#
#   total        586,176,148 records   800.89 GB
#
# Why four passes over works cost one read
#
# works is 93% of the snapshot and feeds four tables. Reading it four times sounds like four times
# the egress and is not, because each pass asks for different columns and Parquet is columnar.
# Measured against one 1,020 MiB file:
#
#   sum(length(id))                            7.04 MiB
#   sum(length(referenced_works))             49.21 MiB
#   sum(length(abstract_inverted_index))     362.12 MiB
#   sum(cityHash64(*))                      1020.37 MiB
#
# So the four passes together move about what one full read moves, and a reader who never touches
# openalex_abstracts never pays for the 36% of the corpus that is abstracts. That is the entire
# reason the tables are split the way they are.
#
# The snapshot is a snapshot
#
# Partitioning by updated_date means a work appears exactly once in a release - in the partition
# for the day OpenAlex last touched it - so there is nothing to deduplicate. It also means an
# incremental update is not a matter of reading new partitions: a work edited since the last
# release moves to a new updated_date and its old row is simply absent from the new snapshot. The
# update script therefore reloads whole entities when the release date changes rather than trying
# to diff them. See update/run.sh.

OPENALEX_BUCKET="${OPENALEX_BUCKET:-openalex}"
OPENALEX_HTTP="${OPENALEX_HTTP:-https://openalex.s3.amazonaws.com}"
OPENALEX_PREFIX="${OPENALEX_PREFIX:-data/parquet}"
# Files in flight. Each one is an S3 read plus a sort and an insert; four is enough to saturate the
# link without competing with the other loaders on this machine for memory.
OPENALEX_JOBS="${OPENALEX_JOBS:-4}"
# Which entities to load, and into which tables. A works file is read once per target.
OPENALEX_ENTITIES="${OPENALEX_ENTITIES:-topics institutions sources publishers funders authors works}"

# oa_id <sql expression> - the numeric part of an OpenAlex URL.
#
# https://openalex.org/W2741809807  -> 2741809807
# https://openalex.org/subfields/2210 -> 2210
#
# Trailing digits rather than "skip the prefix letter", because the two shapes above are both in
# the data: works, authors, sources, institutions, topics, publishers and funders carry a letter,
# while a topic's subfield, field and domain do not. The letter is the entity type and is constant
# within a table, so dropping it costs nothing and saves thirty bytes a row - which on five and a
# half billion citation edges is the difference between a join that fits in memory and one that
# does not.
oa_id() { printf "toUInt64OrZero(extract(ifNull(%s, ''), '[0-9]+\$'))" "$1"; }

# oa_manifest - the release manifest, cached for a day. One 678 KB JSON listing every file in the
# snapshot with its size and record count, written last by the publisher, so its presence is how
# you know a release finished.
oa_manifest() {
    local f="$STATE_DIR/manifest.json"
    if [ -s "$f" ] && [ "$(( $(date +%s) - $(stat -c %Y "$f") ))" -lt 86400 ]; then
        echo "$f"; return 0
    fi
    mkdir -p "$STATE_DIR"
    curl -sS --fail --retry 5 --retry-delay 3 --max-time 300 \
        "$OPENALEX_HTTP/$OPENALEX_PREFIX/manifest.json" -o "$f.tmp" \
        || die "could not fetch the release manifest"
    python3 -c "import json,sys; json.load(open(sys.argv[1]))" "$f.tmp" \
        || { rm -f "$f.tmp"; die "the release manifest is not valid JSON"; }
    mv "$f.tmp" "$f"
    echo "$f"
}

# oa_release - the release date the cached manifest describes.
oa_release() {
    python3 -c "import json,sys; print(json.load(open(sys.argv[1]))['date'])" "$(oa_manifest)"
}

# oa_files <entity> - "<key><TAB><updated_date><TAB><bytes><TAB><records>" for every file.
oa_files() {
    python3 - "$(oa_manifest)" "$1" <<'PY'
import json, sys
m = json.load(open(sys.argv[1]))
want = sys.argv[2]
for e in m["entities"]:
    if e["entity"] != want:
        continue
    for f in e["files"]:
        key = f["url"].split("/", 3)[3]            # strip s3://openalex/
        day = key.split("updated_date=")[1].split("/")[0]
        print(f"{key}\t{day}\t{f['meta']['content_length']}\t{f['meta']['record_count']}")
PY
}

################################################################################
# The projections. One per target table; `__URL__` is substituted at load time.
#
# Every column is aliased to its target name. These are server-side INSERT ... SELECT, which match
# by position, but naming them is what makes a column inserted into the wrong slot fail loudly
# instead of quietly - and these tables have runs of same-typed columns where that matters.
#
# Nested fields are read with tupleElement rather than dot notation: `primary_topic.id` parses as a
# column name and fails with NOT_FOUND_COLUMN_IN_BLOCK, which names everything except the problem.
################################################################################

oa_select_works() {
    cat <<SQL
SELECT
    $(oa_id id) AS id,
    ifNull(replaceOne(ifNull(doi, ''), 'https://doi.org/', ''), '') AS doi,
    ifNull(title, '') AS title,
    ifNull(type, '') AS type,
    publication_date,
    toInt16(ifNull(publication_year, 0)) AS publication_year,
    ifNull(language, '') AS language,
    $(oa_id "tupleElement(tupleElement(primary_location, 'source'), 'id')") AS source_id,
    ifNull(tupleElement(tupleElement(primary_location, 'source'), 'display_name'), '') AS source_name,
    ifNull(tupleElement(tupleElement(primary_location, 'source'), 'type'), '') AS source_type,
    ifNull(tupleElement(tupleElement(primary_location, 'source'), 'host_organization_name'), '') AS publisher_name,
    toUInt32($(oa_id "tupleElement(primary_topic, 'id')")) AS topic_id,
    ifNull(tupleElement(primary_topic, 'display_name'), '') AS topic_name,
    ifNull(tupleElement(primary_topic, 'score'), 0) AS topic_score,
    ifNull(tupleElement(open_access, 'is_oa'), false) AS is_oa,
    ifNull(tupleElement(open_access, 'oa_status'), '') AS oa_status,
    ifNull(tupleElement(open_access, 'oa_url'), '') AS oa_url,
    toUInt32(greatest(0, ifNull(cited_by_count, 0))) AS cited_by_count,
    toUInt32(greatest(0, ifNull(referenced_works_count, 0))) AS referenced_works_count,
    toUInt16(least(65535, greatest(0, ifNull(authors_count, 0)))) AS authors_count,
    toUInt16(least(65535, greatest(0, ifNull(institutions_distinct_count, 0)))) AS institutions_distinct_count,
    toUInt8(least(255, greatest(0, ifNull(countries_distinct_count, 0)))) AS countries_distinct_count,
    toUInt8(least(255, greatest(0, ifNull(locations_count, 0)))) AS locations_count,
    toNullable(toFloat32(fwci)) AS fwci,
    ifNull(is_retracted, false) AS is_retracted,
    ifNull(is_paratext, false) AS is_paratext,
    ifNull(has_fulltext, false) AS has_fulltext,
    ifNull(tupleElement(biblio, 'volume'), '') AS volume,
    ifNull(tupleElement(biblio, 'issue'), '') AS issue,
    ifNull(tupleElement(biblio, 'first_page'), '') AS first_page,
    ifNull(tupleElement(biblio, 'last_page'), '') AS last_page,
    -- DateTime64(6) in the source, Date here: these are the day OpenAlex created and last touched
    -- the record, and the microseconds are an artefact of their pipeline. Never null in practice
    -- (0 of 400,000 in the file this was measured on), so the epoch fallback should never fire.
    ifNull(toDate(created_date), toDate('1970-01-01')) AS created_date,
    ifNull(toDate(updated_date), toDate('1970-01-01')) AS updated_date
FROM s3('__URL__', NOSIGN, Parquet)
-- The id below is the alias above, not the source column: aliasing the extracted number onto the
-- name it came from shadows the original, and writing $(oa_id id) again would hand extract() a
-- UInt64. A work with no usable id is a row that can never be joined to anything anyway, and 0 as
-- a primary key would collide every one of them onto the same sort position.
WHERE id != 0
SQL
}

oa_select_references() {
    cat <<SQL
SELECT $(oa_id id) AS work_id, $(oa_id "arrayJoin(referenced_works)") AS referenced_work_id
FROM s3('__URL__', NOSIGN, Parquet)
WHERE work_id != 0 AND notEmpty(referenced_works)
SQL
}

# arrayZip(arrayEnumerate(x), x) rather than a positional join: arrayEnumerate gives the 1-based
# index, which is the author order the paper printed and the only thing that distinguishes a first
# author from a last one.
oa_select_authorships() {
    cat <<SQL
WITH arrayJoin(arrayZip(arrayEnumerate(authorships), authorships)) AS a
SELECT
    $(oa_id id) AS work_id,
    toUInt16(a.1) AS author_position,
    $(oa_id "tupleElement(tupleElement(a.2, 'author'), 'id')") AS author_id,
    ifNull(tupleElement(a.2, 'raw_author_name'), '') AS raw_author_name,
    arrayMap(x -> $(oa_id x), arrayMap(i -> tupleElement(i, 'id'), tupleElement(a.2, 'institutions'))) AS institution_ids,
    arrayMap(x -> ifNull(x, ''), tupleElement(a.2, 'countries')) AS countries,
    ifNull(tupleElement(a.2, 'is_corresponding'), false) AS is_corresponding
FROM s3('__URL__', NOSIGN, Parquet)
WHERE work_id != 0 AND notEmpty(authorships)
SQL
}

oa_select_abstracts() {
    cat <<SQL
SELECT $(oa_id id) AS work_id, abstract_inverted_index AS inverted_index
FROM s3('__URL__', NOSIGN, Parquet)
WHERE work_id != 0 AND notEmpty(ifNull(abstract_inverted_index, ''))
SQL
}

oa_select_authors() {
    cat <<SQL
SELECT
    $(oa_id id) AS id,
    ifNull(display_name, '') AS display_name,
    arrayMap(x -> ifNull(x, ''), display_name_alternatives) AS display_name_alternatives,
    replaceOne(ifNull(orcid, ''), 'https://orcid.org/', '') AS orcid,
    toUInt32(greatest(0, ifNull(works_count, 0))) AS works_count,
    toUInt32(greatest(0, ifNull(cited_by_count, 0))) AS cited_by_count,
    toUInt32(greatest(0, ifNull(tupleElement(summary_stats, 'h_index'), 0))) AS h_index,
    toUInt32(greatest(0, ifNull(tupleElement(summary_stats, 'i10_index'), 0))) AS i10_index,
    toFloat32(ifNull(tupleElement(summary_stats, '2yr_mean_citedness'), 0)) AS mean_citedness,
    arrayMap(x -> $(oa_id x), arrayMap(i -> tupleElement(i, 'id'), last_known_institutions)) AS last_known_institution_ids,
    ifNull(toDate(updated_date), toDate('1970-01-01')) AS updated_date
FROM s3('__URL__', NOSIGN, Parquet)
WHERE id != 0
SQL
}

oa_select_sources() {
    cat <<SQL
SELECT
    $(oa_id id) AS id,
    ifNull(display_name, '') AS display_name,
    ifNull(type, '') AS type,
    ifNull(issn_l, '') AS issn_l,
    arrayMap(x -> ifNull(x, ''), issn) AS issn,
    $(oa_id host_organization) AS host_organization_id,
    ifNull(host_organization_name, '') AS host_organization_name,
    ifNull(country_code, '') AS country_code,
    ifNull(is_oa, false) AS is_oa,
    ifNull(is_in_doaj, false) AS is_in_doaj,
    toUInt32(greatest(0, ifNull(works_count, 0))) AS works_count,
    toUInt32(greatest(0, ifNull(oa_works_count, 0))) AS oa_works_count,
    toUInt64(greatest(0, ifNull(cited_by_count, 0))) AS cited_by_count,
    toUInt32(greatest(0, ifNull(tupleElement(summary_stats, 'h_index'), 0))) AS h_index,
    toUInt32(greatest(0, ifNull(apc_usd, 0))) AS apc_usd,
    ifNull(homepage_url, '') AS homepage_url,
    toInt16(ifNull(first_publication_year, 0)) AS first_publication_year,
    toInt16(ifNull(last_publication_year, 0)) AS last_publication_year,
    ifNull(toDate(updated_date), toDate('1970-01-01')) AS updated_date
FROM s3('__URL__', NOSIGN, Parquet)
WHERE id != 0
SQL
}

oa_select_institutions() {
    cat <<SQL
SELECT
    $(oa_id id) AS id,
    replaceOne(ifNull(ror, ''), 'https://ror.org/', '') AS ror,
    ifNull(display_name, '') AS display_name,
    ifNull(type, '') AS type,
    ifNull(country_code, '') AS country_code,
    arrayMap(x -> $(oa_id x), lineage) AS lineage,
    toFloat32(ifNull(tupleElement(geo, 'latitude'), 0)) AS latitude,
    toFloat32(ifNull(tupleElement(geo, 'longitude'), 0)) AS longitude,
    ifNull(tupleElement(geo, 'city'), '') AS city,
    ifNull(tupleElement(geo, 'region'), '') AS region,
    toUInt32(greatest(0, ifNull(works_count, 0))) AS works_count,
    toUInt64(greatest(0, ifNull(cited_by_count, 0))) AS cited_by_count,
    toUInt32(greatest(0, ifNull(tupleElement(summary_stats, 'h_index'), 0))) AS h_index,
    ifNull(homepage_url, '') AS homepage_url,
    ifNull(toDate(updated_date), toDate('1970-01-01')) AS updated_date
FROM s3('__URL__', NOSIGN, Parquet)
WHERE id != 0
SQL
}

oa_select_topics() {
    cat <<SQL
SELECT
    toUInt32($(oa_id id)) AS id,
    ifNull(display_name, '') AS display_name,
    ifNull(description, '') AS description,
    arrayMap(x -> ifNull(x, ''), keywords) AS keywords,
    toUInt32($(oa_id "tupleElement(subfield, 'id')")) AS subfield_id,
    ifNull(tupleElement(subfield, 'display_name'), '') AS subfield_name,
    toUInt32($(oa_id "tupleElement(field, 'id')")) AS field_id,
    ifNull(tupleElement(field, 'display_name'), '') AS field_name,
    toUInt32($(oa_id "tupleElement(domain, 'id')")) AS domain_id,
    ifNull(tupleElement(domain, 'display_name'), '') AS domain_name,
    toUInt32(greatest(0, ifNull(works_count, 0))) AS works_count,
    toUInt64(greatest(0, ifNull(cited_by_count, 0))) AS cited_by_count,
    ifNull(toDate(updated_date), toDate('1970-01-01')) AS updated_date
FROM s3('__URL__', NOSIGN, Parquet)
WHERE id != 0
SQL
}

oa_select_publishers() {
    cat <<SQL
SELECT
    $(oa_id id) AS id,
    ifNull(display_name, '') AS display_name,
    arrayMap(x -> ifNull(x, ''), alternate_titles) AS alternate_titles,
    arrayMap(x -> ifNull(x, ''), country_codes) AS country_codes,
    toUInt8(greatest(0, ifNull(hierarchy_level, 0))) AS hierarchy_level,
    arrayMap(x -> $(oa_id x), lineage) AS lineage,
    toUInt32(greatest(0, ifNull(works_count, 0))) AS works_count,
    toUInt64(greatest(0, ifNull(cited_by_count, 0))) AS cited_by_count,
    toUInt32(greatest(0, ifNull(tupleElement(summary_stats, 'h_index'), 0))) AS h_index,
    ifNull(toDate(updated_date), toDate('1970-01-01')) AS updated_date
FROM s3('__URL__', NOSIGN, Parquet)
WHERE id != 0
SQL
}

oa_select_funders() {
    cat <<SQL
SELECT
    $(oa_id id) AS id,
    ifNull(display_name, '') AS display_name,
    arrayMap(x -> ifNull(x, ''), alternate_titles) AS alternate_titles,
    ifNull(country_code, '') AS country_code,
    -- A funder's ROR and Crossref id live inside the ids tuple; unlike institutions, there is no
    -- top-level ror column on this entity.
    replaceOne(ifNull(tupleElement(ids, 'ror'), ''), 'https://ror.org/', '') AS ror,
    ifNull(tupleElement(ids, 'crossref'), '') AS crossref_id,
    toUInt32(greatest(0, ifNull(awards_count, 0))) AS awards_count,
    toUInt32(greatest(0, ifNull(works_count, 0))) AS works_count,
    toUInt64(greatest(0, ifNull(cited_by_count, 0))) AS cited_by_count,
    toUInt32(greatest(0, ifNull(tupleElement(summary_stats, 'h_index'), 0))) AS h_index,
    ifNull(toDate(updated_date), toDate('1970-01-01')) AS updated_date
FROM s3('__URL__', NOSIGN, Parquet)
WHERE id != 0
SQL
}

# oa_targets <entity> - "<table>:<select function>" for each table the entity feeds.
oa_targets() {
    case "$1" in
        works)        printf 'openalex_works:oa_select_works\nopenalex_references:oa_select_references\nopenalex_authorships:oa_select_authorships\nopenalex_abstracts:oa_select_abstracts\n' ;;
        authors)      printf 'openalex_authors:oa_select_authors\n' ;;
        sources)      printf 'openalex_sources:oa_select_sources\n' ;;
        institutions) printf 'openalex_institutions:oa_select_institutions\n' ;;
        topics)       printf 'openalex_topics:oa_select_topics\n' ;;
        publishers)   printf 'openalex_publishers:oa_select_publishers\n' ;;
        funders)      printf 'openalex_funders:oa_select_funders\n' ;;
        *) die "unknown entity: $1" ;;
    esac
}

# oa_load_file <entity> <target table> <select function> <key> <updated_date> <bytes> <records>
# One file into one table, one INSERT, one ledger row.
oa_load_file() {
    local entity="$1" target="$2" fn="$3" key="$4" day="$5" bytes="$6" records="$7"
    local url="$OPENALEX_HTTP/$key" qid rows sel release
    release="$(oa_release)"
    qid="oa-$target-$(echo "$key" | tr -c 'a-zA-Z0-9' '-')"
    sel="$("$fn" | sed "s#__URL__#$url#")"

    local out
    if ! out="$(ch_query "INSERT INTO \`$DB\`.\`$target\` $sel" --query_id "$qid" \
            --max_insert_threads 4 --max_threads 4 \
            --min_insert_block_size_rows 1000000 --min_insert_block_size_bytes 1000000000 \
            --max_memory_usage 20000000000 2>&1)"; then
        warn "$target: $key failed: $(printf '%s' "$out" | grep -aiE 'DB::Exception' | head -1 | cut -c1-200)"
        drop_parts_of "$target" "$qid"
        return 1
    fi
    rows="$(inserted_rows "$qid")"

    # Zero rows is legitimate for the exploded tables - a file of works with no references, no
    # authorships or no abstracts is possible - but never for the entity tables, where every record
    # becomes a row. Recording a zero there would hide the failure the ledger exists to catch.
    case "$target" in
        openalex_references|openalex_authorships|openalex_abstracts) ;;
        *) if [ "${rows:-0}" = 0 ]; then
               warn "$target: $key wrote no rows from $records records; not recording it"
               drop_parts_of "$target" "$qid"
               return 1
           fi ;;
    esac

    ch_query "INSERT INTO \`$DB\`.openalex_files
              (entity, target, file, updated_date, bytes, source_rows, rows_loaded, snapshot_date)
              VALUES ('$entity', '$target', '$key', toDate('$day'), $bytes, $records, ${rows:-0}, toDate('$release'))" >/dev/null
    log "$target: $(basename "$(dirname "$key")")/$(basename "$key") -> $(printf "%'d" "${rows:-0}") rows"
}
