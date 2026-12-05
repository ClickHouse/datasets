# Go modules: every line of every module, at the newest release version.
#
# About 2.47 million modules. Go has no registry: a module is a VCS repository at a tag, and
# proxy.golang.org is a caching mirror of all of them.
#
# THE INDEX IS ONE BIGQUERY QUERY, NOT A 31,600-REQUEST CURSOR WALK. Go's own enumeration
# endpoint, index.golang.org/index, pages 2,000 entries at a time through roughly 63 million
# version records and cannot be parallelised, because each page's cursor comes from the last.
# deps.dev has already done that walk weekly, with its own version ordering in
# VersionInfo.Ordinal - which for Go resolves pseudo-versions as well as semver.
#
# Two details of the proxy protocol that bite (both verified, see fetch.py):
#   - module paths and versions are CASE-ESCAPED, an uppercase letter written as `!` plus its
#     lowercase. The unescaped form is a 404, not a redirect.
#   - a module zip's entries are prefixed with the WHOLE module path plus `@version/`, which
#     contains slashes, so the shared Wrapper is not the right tool.
#
# GO_JOBS=8 against proxy.golang.org, which is Google-run and built to be fetched from.


GO_PROXY="${GO_PROXY:-https://proxy.golang.org}"
GO_UA="${GO_UA:-ClickHouse public datasets (datasets@clickhouse.com)}"
export GO_PROXY GO_UA
GO_JOBS="${GO_JOBS:-8}"
GO_CHUNK="${GO_CHUNK:-2000}"

GO_TABLES=(go_modules go_files go_lines)

go_fingerprint() {
    python3 -I -c "
import json, sys
for line in open(sys.argv[1], encoding='utf-8'):
    d = json.loads(line)
    print(d['name'] + '\t' + d['version'])
" "$1" | chl --query "SELECT groupBitXor(cityHash64(c1, c2)) FROM table" \
             --input-format TabSeparated --structure 'c1 String, c2 String' --output-format TSVRaw
}

go_live_fingerprint() {
    table_exists go_modules || { echo 0; return; }
    ch_query "SELECT ifNull(groupBitXor(cityHash64(name, version)), 0)
              FROM \`$DB\`.go_modules WHERE lines > 0"
}

# deps.dev snapshots are weekly; the Snapshots table is small and free to read.
go_latest_snapshot() {
    ch_query "SELECT toString(toDate(max(Time)))
              FROM bigquery(${GO_BQ_COLLECTION:-deps_dev_bq}, dataset='deps_dev_v1', table='Snapshots')"
}

go_export() {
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
    # 48,734,953 rows for GO, against 6,906 rows/s through `bq query`.
    log "reading the go index from BigQuery"
    ch_query "$(sed -e "s/__COLLECTION__/${GO_BQ_COLLECTION:-deps_dev_bq}/" \
                    -e "s/__SNAPSHOT__/$snapshot/g" "$DATASET_DIR/sql/newest_versions.sql") \
              FORMAT CSVWithNames" \
              --max_threads "${GO_BQ_THREADS:-16}" --bigquery_use_storage_read_api 1 \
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

go_run() {
    local work="$WORK_DIR" export="$WORK_DIR/versions.csv.gz"
    local rows="$WORK_DIR/packages.jsonl" man="$WORK_DIR/manifest.jsonl"
    local todo="$WORK_DIR/todo.jsonl" have="$WORK_DIR/have.txt" keys="$WORK_DIR/keys.tsv"
    local s_lines s_files s_modules chunk n i total empty snapshot

    mkdir -p "$work"
    [ -n "${BQ_BILLING_PROJECT:-}" ] \
        || die "BQ_BILLING_PROJECT is unset; run lib/bigquery-credentials.sh"

    snapshot="$(go_latest_snapshot)"
    [ -n "$snapshot" ] || die "could not read the deps.dev snapshot list"
    snapshot="$(pin_snapshot "$WORK_DIR/snapshot" go_lines_staging "$snapshot")"
    log "deps.dev snapshot: $snapshot"
    go_export "$export" "$snapshot"

    # Go has no equivalent of npm's _all_docs total, so there is no second number to check
    # the snapshot against. What there is instead: index.golang.org's feed is append-only and
    # strictly increasing, so a snapshot that has gone backwards shows up as a module count
    # below the floor.
    python3 -I "$DATASET_DIR/parse_index.py" "$export" --rows "$rows" --manifest "$man" >&2
    python3 -I -c "
import json, sys
k = open(sys.argv[2], 'w', encoding='utf-8')
for line in open(sys.argv[1], encoding='utf-8'):
    d = json.loads(line)
    k.write(d['name'] + '\t' + d['version'] + '\n')
" "$man" "$keys"
    total="$(grep -c . "$man")"
    log "$(printf "%'d" "$total") modules in the deps.dev snapshot"

    [ "$total" -ge "${GO_MIN_MODULES:-2000000}" ] \
        || die "only $total modules in the deps.dev snapshot; it looks short"

    if [ -n "${GO_LIMIT:-}" ]; then
        warn "GO_LIMIT=$GO_LIMIT: loading a sample, not the dataset"
        for f in "$man" "$rows" "$keys"; do head -n "$GO_LIMIT" "$f" > "$f.tmp" && mv "$f.tmp" "$f"; done
        total="$GO_LIMIT"
    fi

    if [ "$(go_fingerprint "$man")" = "$(go_live_fingerprint)" ] && [ "${GO_FORCE:-0}" != 1 ]; then
        log "the index is unchanged since the last load; nothing to do"
        return 0
    fi

    s_lines="$(resume_staging go_lines "$keys" go_lines_staging)"
    s_files="$(resume_staging go_files "$keys" go_files_staging)"
    s_modules="$(create_staging go_modules)"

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
    log "$(printf "%'d" "$n") of $(printf "%'d" "$total") module(s) to fetch, $GO_JOBS at a time"
    rm -rf "$work/chunks"; mkdir -p "$work/chunks"
    split -l "$GO_CHUNK" -d -a 5 "$todo" "$work/chunks/c" 2>/dev/null || true
    i=0
    for chunk in "$work/chunks"/c*; do
        [ -s "$chunk" ] || continue
        i=$((i + 1))
        GO_JOBS="$GO_JOBS" python3 -I "$DATASET_DIR/fetch.py" --manifest "$chunk" \
            --lines "$work/lines.jsonl" --files "$work/files.jsonl" --jobs "$GO_JOBS" \
            || die "chunk $i failed"
        ch_insert_file "$s_lines" "$work/lines.jsonl" JSONEachRow
        ch_insert_file "$s_files" "$work/files.jsonl" JSONEachRow
        rm -f "$work/lines.jsonl" "$work/files.jsonl"
        log "chunk $i of $(( (n + GO_CHUNK - 1) / GO_CHUNK )): $(printf "%'d" "$(ch_query "SELECT count() FROM \`$DB\`.\`$s_lines\`")") lines staged"
    done

    ch_query "DROP TABLE IF EXISTS \`$DB\`.go_keys_expected"
    ch_query "CREATE TABLE \`$DB\`.go_keys_expected (name String, version String)
              ENGINE = MergeTree ORDER BY name SETTINGS disk = '$(dataset_disk)'"
    ch_insert_file go_keys_expected "$keys" TabSeparated
    empty="$(ch_query "
        SELECT count() FROM \`$DB\`.go_keys_expected AS e
        LEFT ANTI JOIN (SELECT DISTINCT name, version FROM \`$DB\`.\`$s_files\`) AS f
        USING (name, version)")"
    ch_query "DROP TABLE IF EXISTS \`$DB\`.go_keys_expected"
    log "$(printf "%'d" "$empty") of $(printf "%'d" "$total") modules produced no rows"
    # deps.dev's snapshot is up to a week old, so packages unpublished since will 404, and an
    # empty tarball is legal. The bound is a share rather than a count at this scale.
    #
    # Go's share is LARGE and that is the ecosystem, not a fault here. A module path is a VCS
    # location, so every repository that has been deleted, renamed or made private since the
    # snapshot is gone, and the index carries a long tail that was never meant to last - one
    # chunk of 2,000 was 1,989 ephemeral localhost tunnels (*.lhr.life). Measured over the first
    # 393 chunks of the 2026-11-23 snapshot: 131,169 of 786,000, or 16.7%. The 5% this started
    # with would have let the load run its full ten days and then refuse to swap at the very
    # end. 35% leaves room for a worse tail while still catching the failure this guards against,
    # which is the proxy refusing us wholesale and the share going to nearly 100%.
    python3 -I -c "
import sys
sys.exit(0 if int(sys.argv[1]) / max(int(sys.argv[2]), 1) < float(sys.argv[3]) else 1)
" "$empty" "$total" "${GO_MAX_EMPTY_SHARE:-0.35}" \
        || die "$empty of $total packages produced nothing; the load is short, refusing to swap"

    log "building the module table from what was read"
    ch --query "INSERT INTO \`$DB\`.\`$s_modules\`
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

    replace_from_staging go_lines "$s_lines"
    replace_from_staging go_files "$s_files"
    replace_from_staging go_modules "$s_modules"
    log "loaded $(printf "%'d" "$(table_rows go_lines)") lines from $(table_rows go_modules) modules"
}
