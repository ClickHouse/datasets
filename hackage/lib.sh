# Hackage: every line of every Haskell package, at its newest preferred version.
#
# 19,737 packages out of 155,949 releases, and about 2 GB of tarballs - the smallest of the
# package corpora by a wide margin, and the only one where nothing has ever been deleted.
#
# The index is `01-index.tar.gz`, 141 MB. NOT `packages/index.tar.gz`, which is the legacy
# form: it carries one .cabal per release where 01-index carries the full revision history,
# 202,935 files for the same 155,949 releases. Reading the legacy one silently reports every
# package as being on revision 1.
#
# hackage.haskell.org is run by haskell.org's infrastructure team and is Fastly-fronted. Six at
# a time; the whole fetch is under ten minutes at that rate, so there is nothing to gain by
# going harder.

HACKAGE_INDEX="${HACKAGE_INDEX:-https://hackage.haskell.org/01-index.tar.gz}"
HACKAGE_DEPRECATED="${HACKAGE_DEPRECATED:-https://hackage.haskell.org/packages/deprecated.json}"
HACKAGE_MIRROR="${HACKAGE_MIRROR:-https://hackage.haskell.org}"
HACKAGE_UA="${HACKAGE_UA:-ClickHouse public datasets (datasets@clickhouse.com)}"
export HACKAGE_MIRROR HACKAGE_UA
HACKAGE_JOBS="${HACKAGE_JOBS:-6}"
HACKAGE_CHUNK="${HACKAGE_CHUNK:-1000}"

HACKAGE_TABLES=(hackage_packages hackage_files hackage_lines)

hackage_fingerprint() {
    python3 -I -c "
import json, sys
for line in open(sys.argv[1], encoding='utf-8'):
    d = json.loads(line)
    print(d['name'] + '\t' + d['version'])
" "$1" | chl --query "SELECT groupBitXor(cityHash64(c1, c2)) FROM table" \
             --input-format TabSeparated --structure 'c1 String, c2 String' --output-format TSVRaw
}

hackage_live_fingerprint() {
    table_exists hackage_packages || { echo 0; return; }
    ch_query "SELECT ifNull(groupBitXor(cityHash64(name, version)), 0)
              FROM \`$DB\`.hackage_packages WHERE lines > 0"
}

hackage_run() {
    local work="$WORK_DIR" idx="$WORK_DIR/01-index.tar.gz" dep="$WORK_DIR/deprecated.json"
    local rows="$WORK_DIR/packages.jsonl" man="$WORK_DIR/manifest.jsonl"
    local todo="$WORK_DIR/todo.jsonl" have="$WORK_DIR/have.txt" keys="$WORK_DIR/keys.tsv"
    local s_lines s_files s_pkgs chunk n i total empty

    mkdir -p "$work"
    log "fetching the index"
    curl -fsS --max-time 600 -A "$HACKAGE_UA" "$HACKAGE_INDEX" -o "$idx" \
        || die "could not fetch $HACKAGE_INDEX"
    curl -fsS --max-time 300 -A "$HACKAGE_UA" "$HACKAGE_DEPRECATED" -o "$dep" \
        || die "could not fetch $HACKAGE_DEPRECATED"
    python3 -I "$DATASET_DIR/parse_index.py" "$idx" --deprecated "$dep" \
        --rows "$rows" --manifest "$man" >&2
    python3 -I -c "
import json, sys
k = open(sys.argv[2], 'w', encoding='utf-8')
for line in open(sys.argv[1], encoding='utf-8'):
    d = json.loads(line)
    k.write(d['name'] + '\t' + d['version'] + '\n')
" "$man" "$keys"
    total="$(grep -c . "$man")"

    if [ -n "${HACKAGE_LIMIT:-}" ]; then
        warn "HACKAGE_LIMIT=$HACKAGE_LIMIT: loading a sample, not the dataset"
        for f in "$man" "$rows" "$keys"; do head -n "$HACKAGE_LIMIT" "$f" > "$f.tmp" && mv "$f.tmp" "$f"; done
        total="$HACKAGE_LIMIT"
    fi

    if [ "$(hackage_fingerprint "$man")" = "$(hackage_live_fingerprint)" ] && [ "${HACKAGE_FORCE:-0}" != 1 ]; then
        log "the index is unchanged since the last load; nothing to do"
        return 0
    fi

    s_lines="$(resume_staging hackage_lines "$keys" hackage_lines_staging)"
    s_files="$(resume_staging hackage_files "$keys" hackage_files_staging)"
    s_pkgs="$(create_staging hackage_packages)"

    ch_query "SELECT DISTINCT name FROM \`$DB\`.\`$s_files\`" > "$have" 2>/dev/null || : > "$have"
    if [ -s "$have" ]; then
        log "resuming: $(grep -c . "$have") package(s) already staged"
        python3 -I -c "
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
    log "$n of $total package(s) to fetch, $HACKAGE_JOBS at a time"
    rm -rf "$work/chunks"; mkdir -p "$work/chunks"
    split -l "$HACKAGE_CHUNK" -d -a 4 "$todo" "$work/chunks/c" 2>/dev/null || true
    i=0
    for chunk in "$work/chunks"/c*; do
        [ -s "$chunk" ] || continue
        i=$((i + 1))
        HACKAGE_JOBS="$HACKAGE_JOBS" python3 -I "$DATASET_DIR/fetch.py" --manifest "$chunk" \
            --lines "$work/lines.jsonl" --files "$work/files.jsonl" --jobs "$HACKAGE_JOBS" \
            || die "chunk $i failed"
        ch_insert_file "$s_lines" "$work/lines.jsonl" JSONEachRow
        ch_insert_file "$s_files" "$work/files.jsonl" JSONEachRow
        rm -f "$work/lines.jsonl" "$work/files.jsonl"
        log "chunk $i of $(( (n + HACKAGE_CHUNK - 1) / HACKAGE_CHUNK )): $(printf "%'d" "$(ch_query "SELECT count() FROM \`$DB\`.\`$s_lines\`")") lines staged"
    done

    # Against the index, not against our own output: two tables written by the same pass agree
    # with each other even when both are wrong.
    ch_query "DROP TABLE IF EXISTS \`$DB\`.hackage_keys_expected"
    ch_query "CREATE TABLE \`$DB\`.hackage_keys_expected (name String, version String)
              ENGINE = MergeTree ORDER BY name SETTINGS disk = '$(dataset_disk)'"
    ch_insert_file hackage_keys_expected "$keys" TabSeparated
    empty="$(ch_query "
        SELECT count() FROM \`$DB\`.hackage_keys_expected AS e
        LEFT ANTI JOIN (SELECT DISTINCT name, version FROM \`$DB\`.\`$s_files\`) AS f
        USING (name, version)")"
    ch_query "DROP TABLE IF EXISTS \`$DB\`.hackage_keys_expected"
    log "$empty of $total packages produced no rows"
    # What Hackage removes is spam (410 Gone), not routine yanks, so a release in the index
    # missing from the archive is rare. The bound is correspondingly tight.
    [ "${empty:-999999}" -le "${HACKAGE_MAX_EMPTY:-50}" ] \
        || die "$empty packages produced nothing; the load is short, refusing to swap"

    log "building the package table from what was read"
    ch --query "INSERT INTO \`$DB\`.\`$s_pkgs\`
        SELECT p.name, p.version, p.total_versions, p.deprecated_versions, p.version_deprecated,
               p.revisions, p.deprecated, p.in_favour_of, p.synopsis, p.license, p.author,
               p.maintainer, p.category, p.homepage,
               ifNull(f.files, 0), ifNull(f.text_files, 0), ifNull(f.lines, 0), ifNull(f.bytes, 0)
        FROM input('name String, version String, total_versions UInt32,
                    deprecated_versions UInt32, version_deprecated UInt8, revisions UInt32,
                    deprecated UInt8, in_favour_of Array(String), synopsis String,
                    license String, author String, maintainer String, category String,
                    homepage String') AS p
        LEFT JOIN (
            SELECT name, version, count() AS files, countIf(skipped = '') AS text_files,
                   sum(lines) AS lines, sum(size) AS bytes
            FROM \`$DB\`.\`$s_files\` GROUP BY name, version
        ) AS f ON f.name = p.name AND f.version = p.version
        FORMAT JSONEachRow" < "$rows"

    replace_from_staging hackage_lines "$s_lines"
    replace_from_staging hackage_files "$s_files"
    replace_from_staging hackage_packages "$s_pkgs"
    log "loaded $(printf "%'d" "$(table_rows hackage_lines)") lines from $(table_rows hackage_packages) packages"
}
