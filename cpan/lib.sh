# CPAN: every line of every Perl distribution, reloaded whole from the current index.
#
# 44,619 distributions, about 15 GB, roughly 200 million lines. CPAN publishes
# `modules/02packages.details.txt.gz` - the file every CPAN client reads - and an archive per
# distribution under `authors/id/`. The index names one archive per module, always the newest
# the author uploaded, so this is current CPAN rather than BackPAN.
#
# CPAN_MIRROR is cpan.metacpan.org, a CDN-backed mirror the MetaCPAN project runs for automated
# clients. The volunteer mirrors listed at cpan.org are not for pulling the whole network
# through, and www.cpan.org redirects to one of them. CPAN_JOBS=6 and does not need raising.

CPAN_MIRROR="${CPAN_MIRROR:-https://cpan.metacpan.org}"
CPAN_UA="${CPAN_UA:-ClickHouse public datasets (datasets@clickhouse.com)}"
export CPAN_MIRROR CPAN_UA
CPAN_JOBS="${CPAN_JOBS:-6}"
CPAN_CHUNK="${CPAN_CHUNK:-1000}"

CPAN_TABLES=(cpan_distributions cpan_files cpan_lines)

cpan_index() {
    curl -fsS --max-time 300 -A "$CPAN_UA" "$CPAN_MIRROR/modules/02packages.details.txt.gz" \
        | gunzip > "$1" || die "could not fetch the 02packages index"
    grep -q '^File:' "$1" || die "02packages came back without its header"
}

# The same order-independent XOR of a hash per (distribution, version) that CRAN and Debian use:
# one number against one number, no ledger. Only distributions whose archive was actually read
# count on the live side.
cpan_fingerprint() {
    python3 -c "
import json, sys
for line in open(sys.argv[1], encoding='utf-8'):
    d = json.loads(line)
    print(d['distribution'] + '\t' + d['version'])
" "$1" | chl --query "SELECT groupBitXor(cityHash64(c1, c2)) FROM table" \
             --input-format TabSeparated --structure 'c1 String, c2 String' --output-format TSVRaw
}

cpan_live_fingerprint() {
    table_exists cpan_distributions || { echo 0; return; }
    ch_query "SELECT ifNull(groupBitXor(cityHash64(distribution, version)), 0)
              FROM \`$DB\`.cpan_distributions WHERE lines > 0"
}

cpan_run() {
    local work="$WORK_DIR" idx="$WORK_DIR/02packages" rows="$WORK_DIR/dists.jsonl"
    local man="$WORK_DIR/manifest.jsonl" todo="$WORK_DIR/todo.jsonl" have="$WORK_DIR/have.txt"
    local s_lines s_files s_dists chunk n i total empty

    mkdir -p "$work"
    log "fetching the module index"
    cpan_index "$idx"
    python3 "$DATASET_DIR/parse_index.py" "$idx" --rows "$rows" --manifest "$man" >&2
    total="$(grep -c . "$man")"

    if [ -n "${CPAN_LIMIT:-}" ]; then
        warn "CPAN_LIMIT=$CPAN_LIMIT: loading a sample, not the dataset"
        head -n "$CPAN_LIMIT" "$man" > "$man.tmp" && mv "$man.tmp" "$man"
        head -n "$CPAN_LIMIT" "$rows" > "$rows.tmp" && mv "$rows.tmp" "$rows"
        total="$CPAN_LIMIT"
    fi

    if [ "$(cpan_fingerprint "$man")" = "$(cpan_live_fingerprint)" ] && [ "${CPAN_FORCE:-0}" != 1 ]; then
        log "the index is unchanged since the last load; nothing to do"
        return 0
    fi

    python3 -c "
import json, sys
for line in open(sys.argv[1], encoding='utf-8'):
    d = json.loads(line)
    print(d['distribution'] + '\t' + d['version'])
" "$man" > "$work/keys.tsv"
    s_lines="$(resume_staging cpan_lines "$work/keys.tsv")"
    s_files="$(resume_staging cpan_files "$work/keys.tsv")"
    s_dists="$(create_staging cpan_distributions)"

    ch_query "SELECT DISTINCT distribution FROM \`$DB\`.\`$s_files\`" > "$have" 2>/dev/null || : > "$have"
    if [ -s "$have" ]; then
        log "resuming: $(grep -c . "$have") distribution(s) already staged"
        python3 -c "
import json, sys
have = set(l.rstrip('\n') for l in open(sys.argv[1], encoding='utf-8') if l.strip())
out = open(sys.argv[3], 'w', encoding='utf-8')
for line in open(sys.argv[2], encoding='utf-8'):
    if json.loads(line)['distribution'] not in have:
        out.write(line)
" "$have" "$man" "$todo"
    else
        cp "$man" "$todo"
    fi

    n="$(grep -c . "$todo" || true)"
    log "$n of $total distribution(s) to fetch, $CPAN_JOBS at a time"
    rm -rf "$work/chunks"; mkdir -p "$work/chunks"
    split -l "$CPAN_CHUNK" -d -a 4 "$todo" "$work/chunks/c" 2>/dev/null || true
    i=0
    for chunk in "$work/chunks"/c*; do
        [ -s "$chunk" ] || continue
        i=$((i + 1))
        CPAN_JOBS="$CPAN_JOBS" python3 "$DATASET_DIR/fetch.py" --manifest "$chunk" \
            --lines "$work/lines.jsonl" --files "$work/files.jsonl" --jobs "$CPAN_JOBS" \
            || die "chunk $i failed"
        ch_insert_file "$s_lines" "$work/lines.jsonl" JSONEachRow
        ch_insert_file "$s_files" "$work/files.jsonl" JSONEachRow
        rm -f "$work/lines.jsonl" "$work/files.jsonl"
        log "chunk $i: $(printf "%'d" "$(ch_query "SELECT count() FROM \`$DB\`.\`$s_lines\`")") lines staged"
    done

    # Validate against the index, not against our own output - the lesson Debian taught. An
    # archive that produced no rows at all is either an empty distribution or a load that lost
    # it, and only the index can tell us one was expected.
    # Through a table of its own, not file(): the server resolves file() against its own
    # user_files_path, so a path outside it is an error - and the first version of this check
    # swallowed that with `2>/dev/null || echo 0` and reported a clean zero for a load that had
    # dropped 32 distributions. A validation that cannot fail is not a validation.
    ch_query "DROP TABLE IF EXISTS \`$DB\`.cpan_keys_expected"
    ch_query "CREATE TABLE \`$DB\`.cpan_keys_expected (distribution String, version String)
              ENGINE = MergeTree ORDER BY distribution SETTINGS disk = '$(dataset_disk)'"
    ch_insert_file cpan_keys_expected "$work/keys.tsv" TabSeparated
    empty="$(ch_query "
        SELECT count() FROM \`$DB\`.cpan_keys_expected AS e
        LEFT ANTI JOIN (SELECT DISTINCT distribution, version FROM \`$DB\`.\`$s_files\`) AS f
        USING (distribution, version)")"
    ch_query "DROP TABLE IF EXISTS \`$DB\`.cpan_keys_expected"
    log "$empty of $total distributions produced no rows"
    [ "${empty:-999999}" -le "${CPAN_MAX_EMPTY:-200}" ] \
        || die "$empty distributions produced nothing; the load is short, refusing to swap"

    log "building the distribution table from what was read"
    ch --query "INSERT INTO \`$DB\`.\`$s_dists\`
        SELECT d.distribution, d.version, d.author, d.path, d.modules,
               ifNull(f.files, 0), ifNull(f.text_files, 0), ifNull(f.lines, 0), ifNull(f.bytes, 0)
        FROM input('distribution String, version String, author LowCardinality(String),
                    path String, modules Array(String), files UInt32, text_files UInt32,
                    lines UInt64, bytes UInt64') AS d
        LEFT JOIN (
            SELECT distribution, version, count() AS files, countIf(skipped = '') AS text_files,
                   sum(lines) AS lines, sum(size) AS bytes
            FROM \`$DB\`.\`$s_files\` GROUP BY distribution, version
        ) AS f ON f.distribution = d.distribution AND f.version = d.version
        FORMAT JSONEachRow" < "$rows"

    replace_from_staging cpan_lines "$s_lines"
    replace_from_staging cpan_files "$s_files"
    replace_from_staging cpan_distributions "$s_dists"
    log "loaded $(printf "%'d" "$(table_rows cpan_lines)") lines from $(table_rows cpan_distributions) distributions"
}
