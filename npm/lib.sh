# npm: every line of every package, at the newest release version.
#
# 4,602,823 packages - the largest corpus in the collection, and the only one where the index
# costs nothing to obtain.
#
# THE INDEX IS ONE BIGQUERY QUERY, NOT 4.6 MILLION REGISTRY REQUESTS. deps.dev publishes a
# weekly snapshot of every package version it knows about, with its own version ordering in
# `VersionInfo.Ordinal`, so neither the package list nor the semver precedence has to be
# obtained from npm. The registry is then asked only for tarballs - and their URLs are
# derivable from the name and version, including for scoped packages, so there is no
# per-package metadata request either. Two sources, no crawling.
#
# NOT_CONTAINS '>' IS LOAD-BEARING. deps.dev stores synthetic dependency-graph nodes in the
# same Name column as real packages - 8,769,838 of them against 4,602,823 real names, spelled
# like `@-xun/symbiote>3.2.0>mdast-util-tight-comments>micromark-util-symbol`. Without the
# filter this would spend days fetching names that have never existed and record each as "not
# downloadable", which is a silently partial dataset rather than a failure. See
# sql/newest_versions.sql.
#
# The count is cross-checked against replicate.npmjs.com's `_all_docs` total_rows, which is
# npm's own answer and was 4,638,875 on 2026-11-23 - 0.8% apart. A wider gap means deps.dev's
# snapshot has drifted or the filter has stopped matching, and the load stops.
#
# NPM_JOBS=12. registry.npmjs.org is a commercial CDN built for every CI job in the world,
# which is a different kind of host from hackage.haskell.org or pypi.org, but twelve is still
# where this stays without a reason to go further.

NPM_REGISTRY="${NPM_REGISTRY:-https://registry.npmjs.org}"
# The replica's own summary. `/registry/_all_docs?limit=0` used to answer with total_rows and
# now answers 400, which turned the cross-check below into a warning nobody reads; the root
# document carries the same number as doc_count and is one small request.
NPM_REGISTRY_INFO="${NPM_REGISTRY_INFO:-https://replicate.npmjs.com/}"
NPM_UA="${NPM_UA:-ClickHouse public datasets (datasets@clickhouse.com)}"
export NPM_REGISTRY NPM_UA
NPM_JOBS="${NPM_JOBS:-12}"
NPM_CHUNK="${NPM_CHUNK:-5000}"

NPM_TABLES=(npm_packages npm_files npm_lines)

npm_fingerprint() {
    python3 -I -c "
import json, sys
for line in open(sys.argv[1], encoding='utf-8'):
    d = json.loads(line)
    print(d['name'] + '\t' + d['version'])
" "$1" | chl --query "SELECT groupBitXor(cityHash64(c1, c2)) FROM table" \
             --input-format TabSeparated --structure 'c1 String, c2 String' --output-format TSVRaw
}

npm_live_fingerprint() {
    table_exists npm_packages || { echo 0; return; }
    ch_query "SELECT ifNull(groupBitXor(cityHash64(name, version)), 0)
              FROM \`$DB\`.npm_packages WHERE lines > 0"
}

# deps.dev snapshots are weekly; the Snapshots table is small and free to read.
npm_latest_snapshot() {
    ch_query "SELECT toString(toDate(max(Time)))
              FROM bigquery(${NPM_BQ_COLLECTION:-deps_dev_bq}, dataset='deps_dev_v1', table='Snapshots')"
}

npm_export() {
    local out="$1" snapshot="$2" n
    # An export is identified by the snapshot it was taken from, not by its age: a load that runs
    # for days is pinned to one snapshot (see pin_snapshot), and re-reading it buys a file that
    # says the same thing.
    if [ -s "$out" ] && [ -s "$out.snapshot" ] && [ "$(cat "$out.snapshot")" = "$snapshot" ]; then
        log "reusing the deps.dev export of $snapshot"
        return 0
    fi
    # One query, no buckets. The buckets existed because `bq query` holds every row in memory
    # before emitting any, so a 79-million-row export had to be cut into pieces that each fit;
    # the Storage Read API streams over parallel gRPC streams and has no such limit. Measured:
    # 79,115,363 rows in 6.53 s, against 6,906 rows/s through `bq query`.
    log "reading the npm index from BigQuery"
    ch_query "$(sed -e "s/__COLLECTION__/${NPM_BQ_COLLECTION:-deps_dev_bq}/" \
                    -e "s/__SNAPSHOT__/$snapshot/g" "$DATASET_DIR/sql/newest_versions.sql") \
              FORMAT CSVWithNames" \
              --max_threads "${NPM_BQ_THREADS:-16}" --bigquery_use_storage_read_api 1 \
        | gzip -1 > "$out.part" \
        || die "the deps.dev export failed"
    # LINES, not records: a description can contain newlines and the CSV quotes them, so one
    # record can span several lines. This is only a non-empty check; parse_index.py counts.
    # `head -3` closes the pipe and zcat dies of SIGPIPE, which pipefail would turn into a silent
    # exit under `set -e`; the brace group swallows it.
    n="$( { zcat "$out.part" || true; } | head -3 | wc -l )"
    [ "$n" -gt 1 ] || die "the deps.dev export came back empty"
    mv "$out.part" "$out"
    # Which snapshot this file is of, so a later run can tell "still current" from "merely young".
    printf '%s' "$snapshot" > "$out.snapshot"
    log "export complete: $(du -h "$out" | cut -f1) compressed"
}

npm_run() {
    local work="$WORK_DIR" export="$WORK_DIR/versions.csv.gz"
    local rows="$WORK_DIR/packages.jsonl" man="$WORK_DIR/manifest.jsonl"
    local todo="$WORK_DIR/todo.jsonl" have="$WORK_DIR/have.txt" keys="$WORK_DIR/keys.tsv"
    local s_lines s_files s_packages chunk n i total empty snapshot registry_total

    mkdir -p "$work"
    [ -n "${BQ_BILLING_PROJECT:-}" ] \
        || die "BQ_BILLING_PROJECT is unset; run lib/bigquery-credentials.sh"

    snapshot="$(npm_latest_snapshot)"
    [ -n "$snapshot" ] || die "could not read the deps.dev snapshot list"
    snapshot="$(pin_snapshot "$WORK_DIR/snapshot" npm_lines_staging "$snapshot")"
    log "deps.dev snapshot: $snapshot"
    npm_export "$export" "$snapshot"

    # npm's own count, for the cross-check. One request.
    registry_total="$(curl -fsS --max-time 120 -A "$NPM_UA" "$NPM_REGISTRY_INFO" \
        | python3 -I -c "import json,sys; print(json.load(sys.stdin).get('doc_count', 0))" 2>/dev/null || echo 0)"
    log "the registry reports $(printf "%'d" "${registry_total:-0}") packages"

    python3 -I "$DATASET_DIR/parse_index.py" "$export" --rows "$rows" --manifest "$man" >&2
    python3 -I -c "
import json, sys
k = open(sys.argv[2], 'w', encoding='utf-8')
for line in open(sys.argv[1], encoding='utf-8'):
    d = json.loads(line)
    k.write(d['name'] + '\t' + d['version'] + '\n')
" "$man" "$keys"
    total="$(grep -c . "$man")"
    log "$(printf "%'d" "$total") packages in the deps.dev snapshot"

    # Against npm's own number, not against our own output. A drift of more than a tenth means
    # the snapshot is stale or the synthetic-name filter has stopped matching.
    if [ "${registry_total:-0}" -gt 0 ]; then
        python3 -I -c "
import sys
a, b = int(sys.argv[1]), int(sys.argv[2])
sys.exit(0 if abs(a - b) / max(a, b) < 0.10 else 1)
" "$total" "$registry_total" \
            || die "deps.dev has $total packages and the registry reports $registry_total; too far apart to load"
    else
        warn "could not read the registry's package count; the cross-check was skipped"
    fi

    if [ -n "${NPM_LIMIT:-}" ]; then
        warn "NPM_LIMIT=$NPM_LIMIT: loading a sample, not the dataset"
        for f in "$man" "$rows" "$keys"; do head -n "$NPM_LIMIT" "$f" > "$f.tmp" && mv "$f.tmp" "$f"; done
        total="$NPM_LIMIT"
    fi

    if [ "$(npm_fingerprint "$man")" = "$(npm_live_fingerprint)" ] && [ "${NPM_FORCE:-0}" != 1 ]; then
        log "the index is unchanged since the last load; nothing to do"
        return 0
    fi

    s_lines="$(resume_staging npm_lines "$keys" npm_lines_staging)"
    s_files="$(resume_staging npm_files "$keys" npm_files_staging)"
    s_packages="$(create_staging npm_packages)"

    stage_have "$s_lines" "$s_files" "$have"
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
    log "$(printf "%'d" "$n") of $(printf "%'d" "$total") package(s) to fetch, $NPM_JOBS at a time"
    rm -rf "$work/chunks"; mkdir -p "$work/chunks"
    split -l "$NPM_CHUNK" -d -a 5 "$todo" "$work/chunks/c" 2>/dev/null || true
    i=0
    for chunk in "$work/chunks"/c*; do
        [ -s "$chunk" ] || continue
        i=$((i + 1))
        NPM_JOBS="$NPM_JOBS" python3 -I "$DATASET_DIR/fetch.py" --manifest "$chunk" \
            --lines "$work/lines.jsonl" --files "$work/files.jsonl" --jobs "$NPM_JOBS" \
            || die "chunk $i failed"
        ch_insert_file "$s_lines" "$work/lines.jsonl" JSONEachRow
        ch_insert_file "$s_files" "$work/files.jsonl" JSONEachRow
        rm -f "$work/lines.jsonl" "$work/files.jsonl"
        log "chunk $i of $(( (n + NPM_CHUNK - 1) / NPM_CHUNK )): $(printf "%'d" "$(ch_query "SELECT count() FROM \`$DB\`.\`$s_lines\`")") lines staged"
    done

    ch_query "DROP TABLE IF EXISTS \`$DB\`.npm_keys_expected"
    ch_query "CREATE TABLE \`$DB\`.npm_keys_expected (name String, version String)
              ENGINE = MergeTree ORDER BY name SETTINGS disk = '$(dataset_disk)'"
    ch_insert_file npm_keys_expected "$keys" TabSeparated
    empty="$(ch_query "
        SELECT count() FROM \`$DB\`.npm_keys_expected AS e
        LEFT ANTI JOIN (SELECT DISTINCT name, version FROM \`$DB\`.\`$s_files\`) AS f
        USING (name, version)")"
    ch_query "DROP TABLE IF EXISTS \`$DB\`.npm_keys_expected"
    log "$(printf "%'d" "$empty") of $(printf "%'d" "$total") packages produced no rows"
    # deps.dev's snapshot is up to a week old, so packages unpublished since will 404, and an
    # empty tarball is legal. The bound is a share rather than a count at this scale.
    python3 -I -c "
import sys
sys.exit(0 if int(sys.argv[1]) / max(int(sys.argv[2]), 1) < float(sys.argv[3]) else 1)
" "$empty" "$total" "${NPM_MAX_EMPTY_SHARE:-0.05}" \
        || die "$empty of $total packages produced nothing; the load is short, refusing to swap"

    log "building the package table from what was read"
    ch --query "INSERT INTO \`$DB\`.\`$s_packages\`
        SELECT p.name, p.version, p.total_versions, p.description, p.license, p.deprecated,
               toDateTime(p.published_at),
               ifNull(f.files, 0), ifNull(f.text_files, 0), ifNull(f.lines, 0), ifNull(f.bytes, 0)
        FROM input('name String, version String, total_versions UInt32, description String,
                    license String, deprecated String, published_at UInt32') AS p
        LEFT JOIN (
            SELECT name, version, count() AS files, countIf(skipped = '') AS text_files,
                   sum(lines) AS lines, sum(size) AS bytes
            FROM \`$DB\`.\`$s_files\` GROUP BY name, version
        ) AS f ON f.name = p.name AND f.version = p.version
        FORMAT JSONEachRow" < "$rows"

    # The load is over, so the snapshot is no longer pinned: the next run takes whatever
    # deps.dev publishes next. See pin_snapshot.
    rm -f "$WORK_DIR/snapshot"

    replace_from_staging npm_lines "$s_lines"
    replace_from_staging npm_files "$s_files"
    replace_from_staging npm_packages "$s_packages"
    log "loaded $(printf "%'d" "$(table_rows npm_lines)") lines from $(table_rows npm_packages) packages"
}
