# crates.io: every line of every crate, at its newest non-yanked version.
#
# 375,356 crates with a usable version out of 384,101 - the other 8,745 have only yanked
# releases. Roughly 1.3 billion lines behind about 140 GB of .crate archives.
#
# The registry publishes `db-dump.tar.gz` daily: a 2.3 GB export of its PostgreSQL database as
# CSV, holding every crate, every one of its 3.78 million versions, every owner and every
# download count. That removes the enumeration problem completely - no scraping, no pagination,
# no API budget - and it is why this dataset can say how often a crate was downloaded and which
# of its versions were yanked. It is also the only ecosystem here that hands you the answer.
#
# CRATES_MIRROR is static.crates.io, the CDN every `cargo build` pulls from. crates.io's crawler
# policy asks for a user agent naming who you are and how to reach you; CRATES_UA does that.

CRATES_DUMP="${CRATES_DUMP:-https://static.crates.io/db-dump.tar.gz}"
CRATES_MIRROR="${CRATES_MIRROR:-https://static.crates.io}"
CRATES_UA="${CRATES_UA:-ClickHouse public datasets (datasets@clickhouse.com)}"
export CRATES_MIRROR CRATES_UA
CRATES_JOBS="${CRATES_JOBS:-6}"
CRATES_CHUNK="${CRATES_CHUNK:-1000}"

CRATES_TABLES=(crates_io_crates crates_io_files crates_io_lines)

# crates_dump <work dir>  downloads the dump and extracts only the tables we read.
#
# The dump expands to about 10 GB and most of it is the readme column of crates.csv and tables
# this dataset has no use for. Extracting by wildcard keeps it to the four that matter.
crates_dump() {
    local work="$1" tgz="$1/db-dump.tar.gz"
    fetch "$CRATES_DUMP" "$tgz"
    rm -rf "$work/dump"; mkdir -p "$work/dump"
    tar -xzf "$tgz" -C "$work/dump" --strip-components=1 --wildcards \
        '*/data/crates.csv' '*/data/versions.csv' '*/data/crate_downloads.csv' \
        || die "could not extract the dump"
    [ -s "$work/dump/data/versions.csv" ] || die "the dump has no versions.csv"
}

crates_fingerprint() {
    python3 -c "
import json, sys
for line in open(sys.argv[1], encoding='utf-8'):
    d = json.loads(line)
    print(d['name'] + '\t' + d['version'])
" "$1" | chl --query "SELECT groupBitXor(cityHash64(c1, c2)) FROM table" \
             --input-format TabSeparated --structure 'c1 String, c2 String' --output-format TSVRaw
}

crates_live_fingerprint() {
    table_exists crates_io_crates || { echo 0; return; }
    ch_query "SELECT ifNull(groupBitXor(cityHash64(name, version)), 0)
              FROM \`$DB\`.crates_io_crates WHERE lines > 0"
}

crates_run() {
    local work="$WORK_DIR" rows="$WORK_DIR/crates.jsonl" man="$WORK_DIR/manifest.jsonl"
    local todo="$WORK_DIR/todo.jsonl" have="$WORK_DIR/have.txt" keys="$WORK_DIR/keys.tsv"
    local s_lines s_files s_crates chunk n i total empty

    mkdir -p "$work"
    log "fetching the registry dump"
    crates_dump "$work"
    log "turning the dump into one row per crate"
    sed "s#__DATA__#$work/dump/data#g" "$DATASET_DIR/sql/dump_to_rows.sql" > "$work/q.sql"
    ch_local --queries-file "$work/q.sql" > "$rows" || die "the dump query failed"
    python3 -c "
import json, sys
rows, man, keys = sys.argv[1], sys.argv[2], sys.argv[3]
m, k = open(man, 'w', encoding='utf-8'), open(keys, 'w', encoding='utf-8')
for line in open(rows, encoding='utf-8'):
    d = json.loads(line)
    m.write(json.dumps({'name': d['name'], 'version': d['version']}, separators=(',', ':')) + '\n')
    k.write(d['name'] + '\t' + d['version'] + '\n')
" "$rows" "$man" "$keys"
    total="$(grep -c . "$man")"
    log "$total crate(s) with a non-yanked version"

    if [ -n "${CRATES_LIMIT:-}" ]; then
        warn "CRATES_LIMIT=$CRATES_LIMIT: loading a sample, not the dataset"
        for f in "$man" "$rows" "$keys"; do head -n "$CRATES_LIMIT" "$f" > "$f.tmp" && mv "$f.tmp" "$f"; done
        total="$CRATES_LIMIT"
    fi

    if [ "$(crates_fingerprint "$man")" = "$(crates_live_fingerprint)" ] && [ "${CRATES_FORCE:-0}" != 1 ]; then
        log "the registry is unchanged since the last load; nothing to do"
        return 0
    fi

    s_lines="$(resume_staging crates_io_lines "$keys" crates_io_lines_staging)"
    s_files="$(resume_staging crates_io_files "$keys" crates_io_files_staging)"
    s_crates="$(create_staging crates_io_crates)"

    ch_query "SELECT DISTINCT name FROM \`$DB\`.\`$s_files\`" > "$have" 2>/dev/null || : > "$have"
    if [ -s "$have" ]; then
        log "resuming: $(grep -c . "$have") crate(s) already staged"
        python3 -c "
import json, sys
have = set(l.rstrip('\n') for l in open(sys.argv[1], encoding='utf-8') if l.strip())
out = open(sys.argv[3], 'w', encoding='utf-8')
for line in open(sys.argv[2], encoding='utf-8'):
    if json.loads(line)['name'] not in have:
        out.write(line)
" "$have" "$man" "$todo"
    else
        cp "$man" "$todo"
    fi

    n="$(grep -c . "$todo" || true)"
    log "$n of $total crate(s) to fetch, $CRATES_JOBS at a time"
    rm -rf "$work/chunks"; mkdir -p "$work/chunks"
    split -l "$CRATES_CHUNK" -d -a 4 "$todo" "$work/chunks/c" 2>/dev/null || true
    i=0
    for chunk in "$work/chunks"/c*; do
        [ -s "$chunk" ] || continue
        i=$((i + 1))
        CRATES_JOBS="$CRATES_JOBS" python3 "$DATASET_DIR/fetch.py" --manifest "$chunk" \
            --lines "$work/lines.jsonl" --files "$work/files.jsonl" --jobs "$CRATES_JOBS" \
            || die "chunk $i failed"
        ch_insert_file "$s_lines" "$work/lines.jsonl" JSONEachRow
        ch_insert_file "$s_files" "$work/files.jsonl" JSONEachRow
        rm -f "$work/lines.jsonl" "$work/files.jsonl"
        log "chunk $i of $(( (n + CRATES_CHUNK - 1) / CRATES_CHUNK )): $(printf "%'d" "$(ch_query "SELECT count() FROM \`$DB\`.\`$s_lines\`")") lines staged"
    done

    # Against the dump, not against our own output. Two tables written by the same pass agree
    # with each other even when both are wrong; the registry's own list is the only witness.
    ch_query "DROP TABLE IF EXISTS \`$DB\`.crates_keys_expected"
    ch_query "CREATE TABLE \`$DB\`.crates_keys_expected (name String, version String)
              ENGINE = MergeTree ORDER BY name SETTINGS disk = '$(dataset_disk)'"
    ch_insert_file crates_keys_expected "$keys" TabSeparated
    empty="$(ch_query "
        SELECT count() FROM \`$DB\`.crates_keys_expected AS e
        LEFT ANTI JOIN (SELECT DISTINCT name, version FROM \`$DB\`.\`$s_files\`) AS f
        USING (name, version)")"
    ch_query "DROP TABLE IF EXISTS \`$DB\`.crates_keys_expected"
    log "$empty of $total crates produced no rows"
    [ "${empty:-999999}" -le "${CRATES_MAX_EMPTY:-500}" ] \
        || die "$empty crates produced nothing; the load is short, refusing to swap"

    log "building the crate table from what was read"
    ch --date_time_input_format best_effort --query "INSERT INTO \`$DB\`.\`$s_crates\`
        SELECT c.name, c.version, c.description, c.homepage, c.repository, c.documentation,
               c.license, c.keywords, c.categories, c.rust_version, c.edition, c.created_at,
               c.version_created_at, c.updated_at, c.downloads, c.version_downloads,
               c.total_versions, c.yanked_versions, c.crate_size,
               ifNull(f.files, 0), ifNull(f.text_files, 0), ifNull(f.lines, 0), ifNull(f.bytes, 0)
        FROM input('name String, version String, description String, homepage String,
                    repository String, documentation String, license String,
                    keywords Array(LowCardinality(String)), categories Array(LowCardinality(String)),
                    rust_version LowCardinality(String), edition LowCardinality(String),
                    created_at DateTime, version_created_at DateTime, updated_at DateTime,
                    downloads UInt64, version_downloads UInt64, total_versions UInt32,
                    yanked_versions UInt32, crate_size UInt64, files UInt32, text_files UInt32,
                    lines UInt64, bytes UInt64') AS c
        LEFT JOIN (
            SELECT name, version, count() AS files, countIf(skipped = '') AS text_files,
                   sum(lines) AS lines, sum(size) AS bytes
            FROM \`$DB\`.\`$s_files\` GROUP BY name, version
        ) AS f ON f.name = c.name AND f.version = c.version
        FORMAT JSONEachRow" < "$rows"

    replace_from_staging crates_io_lines "$s_lines"
    replace_from_staging crates_io_files "$s_files"
    replace_from_staging crates_io_crates "$s_crates"
    log "loaded $(printf "%'d" "$(table_rows crates_io_lines)") lines from $(table_rows crates_io_crates) crates"
}
