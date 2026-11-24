# PyPI: every line of every source distribution, at the version pip would install.
#
# 1,015,807 projects with an sdist, 821 GiB of archives. The largest of the package corpora to
# fetch, and the one with the heaviest tail: the mean sdist is 847 KB and the median is 12 KB,
# because a minority of projects ship their training data, their reference corpora or their
# compiled wheels-in-waiting inside the source archive.
#
# THE INDEX COMES FROM BIGQUERY. PyPI publishes `distribution_metadata` as a public BigQuery
# table - one row per distribution file, 26.4 million of them - and the alternative is one
# request per project to the simple API, which is a million requests a run against a
# nonprofit's CDN to learn something already published in bulk. Only the small columns are
# read, so the query scans about 2 GiB of the table's 175.8 GiB and costs about a cent.
#
# The export is 10.2 million rows and `bq query` pages them out of the API at roughly 5,000 a
# second, so that step takes half an hour. It cannot use the much faster `bq extract`, which
# needs a destination table, and the service account has `bigquery.jobUser` and nothing else -
# deliberately, see docs/bigquery-credentials.md - so it cannot create one.
#
# THE PROJECT NAMES ARE CROSS-CHECKED against https://pypi.org/simple/, one request, 46 MB.
# The BigQuery table is a mirror and a mirror can go stale; comparing the two is how a load
# finds out rather than quietly shipping last month's PyPI.
#
# PYPI_JOBS=10 and must not be raised. Ten is what bandersnatch - PyPI's own mirroring client -
# caps its workers at, which makes it the number the Warehouse maintainers have blessed for
# bulk reads. The whole fetch is about seventeen hours at that rate.
#
# MONTHLY, not weekly. Every run replaces all three tables, which means re-fetching 821 GiB;
# weekly would be three and a half terabytes a month out of a CDN that Fastly donates to the
# PSF. Monthly is the considerate trade, and PyPI's shape does not change much in four weeks.

PYPI_SIMPLE="${PYPI_SIMPLE:-https://pypi.org/simple/}"
PYPI_FILES="${PYPI_FILES:-https://files.pythonhosted.org/packages}"
PYPI_UA="${PYPI_UA:-ClickHouse public datasets (datasets@clickhouse.com)}"
export PYPI_FILES PYPI_UA
PYPI_JOBS="${PYPI_JOBS:-10}"
PYPI_CHUNK="${PYPI_CHUNK:-2000}"

PYPI_TABLES=(pypi_projects pypi_files pypi_lines)

pypi_fingerprint() {
    python3 -I -c "
import json, sys
for line in open(sys.argv[1], encoding='utf-8'):
    d = json.loads(line)
    print(d['name'] + '\t' + d['version'])
" "$1" | chl --query "SELECT groupBitXor(cityHash64(c1, c2)) FROM table" \
             --input-format TabSeparated --structure 'c1 String, c2 String' --output-format TSVRaw
}

pypi_live_fingerprint() {
    table_exists pypi_projects || { echo 0; return; }
    ch_query "SELECT ifNull(groupBitXor(cityHash64(name, version)), 0)
              FROM \`$DB\`.pypi_projects WHERE lines > 0"
}

# The BigQuery export. Separated out because it is the slow, chargeable step and a rerun
# within PYPI_EXPORT_MAX_AGE_HOURS reuses what is on disk rather than paying for it again.
pypi_export() {
    local out="$1" age b tmp n
    local buckets="${PYPI_EXPORT_BUCKETS:-8}"
    if [ -s "$out" ]; then
        age=$(( ($(date +%s) - $(stat -c %Y "$out")) / 3600 ))
        if [ "$age" -lt "${PYPI_EXPORT_MAX_AGE_HOURS:-24}" ]; then
            log "reusing the BigQuery export from ${age}h ago"
            return 0
        fi
    fi
    [ -n "${BQ_BILLING_PROJECT:-}" ] \
        || die "BQ_BILLING_PROJECT is unset; run lib/bigquery-credentials.sh (see docs/bigquery-credentials.md)"
    bq --quiet --project_id="$BQ_BILLING_PROJECT" query --use_legacy_sql=false --dry_run \
       "SELECT 1" >/dev/null 2>&1 \
        || die "bq cannot create jobs as the service account; run lib/bigquery-credentials.sh"

    # One query per bucket. See sql/newest_sdists.sql for why this is split at all: bq holds
    # every row in memory before emitting any, so a single 10.2 M-row export is 5+ GB of RSS
    # and nothing on disk until it finishes or dies. A finished bucket is kept, so a rerun
    # picks up where it stopped.
    mkdir -p "$out.buckets"
    for (( b = 0; b < buckets; b++ )); do
        tmp="$out.buckets/$b.csv.gz"
        if [ -s "$tmp" ]; then
            log "bucket $((b + 1)) of $buckets: already exported"
            continue
        fi
        log "exporting bucket $((b + 1)) of $buckets from BigQuery"
        sed -e "s/__BUCKETS__/$buckets/g" -e "s/__BUCKET__/$b/g" \
            "$DATASET_DIR/sql/newest_sdists.sql" \
            | bq --quiet --project_id="$BQ_BILLING_PROJECT" query --use_legacy_sql=false \
                 --format=csv 2>"$tmp.err" --max_rows=20000000 \
            | gzip -1 > "$tmp.part" 2>"$tmp.gzerr" || {
            warn "bucket $b failed with status $?; bq said:"
            tail -5 "$tmp.err" 2>/dev/null | grep -viE '^waiting on|current status' >&2 || true
            tail -3 "$tmp.gzerr" 2>/dev/null >&2 || true
            die "the BigQuery export failed on bucket $b"
        }
        # LINES, not records: a `summary` or `description` field can contain newlines, and
        # bq quotes them correctly, so one record can span several lines - bucket 0 of pypi
        # was 5,016,202 lines for 1,274,235 records. This is only a non-empty check; the
        # authoritative record count comes from parse_index.py, which parses the CSV properly.
        # `head -3` closes the pipe, so zcat dies of SIGPIPE - status 141, which pipefail
        # propagates and `set -e` turns into a silent exit, AFTER a nine-minute export. The
        # brace group swallows it. This reproduces only where SIGPIPE has its default
        # disposition: an interactive shell often has it ignored, so the same line tested by
        # hand passes happily and the failure looks like a mystery.
        n="$( { zcat "$tmp.part" || true; } | head -3 | wc -l )"
        [ "$n" -gt 1 ] || die "bucket $b came back empty"
        mv "$tmp.part" "$tmp"
        log "bucket $((b + 1)) of $buckets: $(du -h "$tmp" | cut -f1) compressed"
    done

    # One file, header from the first bucket only.
    : > "$out.part"
    for (( b = 0; b < buckets; b++ )); do
        if [ "$b" -eq 0 ]; then
            cat "$out.buckets/$b.csv.gz" >> "$out.part"
        else
            zcat "$out.buckets/$b.csv.gz" | tail -n +2 | gzip -1 >> "$out.part"
        fi
    done
    mv "$out.part" "$out"
    rm -rf "$out.buckets"
    log "export complete: $(du -h "$out" | cut -f1) compressed"
}

pypi_run() {
    local work="$WORK_DIR" export="$WORK_DIR/sdists.csv.gz" simple="$WORK_DIR/simple.json"
    local rows="$WORK_DIR/projects.jsonl" man="$WORK_DIR/manifest.jsonl"
    local todo="$WORK_DIR/todo.jsonl" have="$WORK_DIR/have.txt" keys="$WORK_DIR/keys.tsv"
    local s_lines s_files s_projects chunk n i total empty unaccounted t

    mkdir -p "$work"
    log "fetching the simple index, for the name cross-check"
    curl -fsS --max-time 900 -A "$PYPI_UA" -H 'Accept: application/vnd.pypi.simple.v1+json' \
        "$PYPI_SIMPLE" -o "$simple" || die "could not fetch $PYPI_SIMPLE"
    pypi_export "$export"

    python3 -I "$DATASET_DIR/parse_index.py" "$export" --names "$simple" \
        --rows "$rows" --manifest "$man" >&2
    python3 -I -c "
import json, sys
k = open(sys.argv[2], 'w', encoding='utf-8')
for line in open(sys.argv[1], encoding='utf-8'):
    d = json.loads(line)
    k.write(d['name'] + '\t' + d['version'] + '\n')
" "$man" "$keys"
    total="$(grep -c . "$man")"
    [ "$total" -ge 900000 ] || die "only $total projects in the index; the export looks short"

    if [ -n "${PYPI_LIMIT:-}" ]; then
        warn "PYPI_LIMIT=$PYPI_LIMIT: loading a sample, not the dataset"
        for f in "$man" "$rows" "$keys"; do head -n "$PYPI_LIMIT" "$f" > "$f.tmp" && mv "$f.tmp" "$f"; done
        total="$PYPI_LIMIT"
    fi

    if [ "$(pypi_fingerprint "$man")" = "$(pypi_live_fingerprint)" ] && [ "${PYPI_FORCE:-0}" != 1 ]; then
        log "the index is unchanged since the last load; nothing to do"
        return 0
    fi

    s_lines="$(resume_staging pypi_lines "$keys" pypi_lines_staging)"
    s_files="$(resume_staging pypi_files "$keys" pypi_files_staging)"
    s_projects="$(create_staging pypi_projects)"

    ch_query "SELECT DISTINCT name FROM \`$DB\`.\`$s_files\`" > "$have" 2>/dev/null || : > "$have"
    if [ -s "$have" ]; then
        log "resuming: $(grep -c . "$have") project(s) already staged"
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
    log "$n of $total project(s) to fetch, $PYPI_JOBS at a time"
    rm -rf "$work/chunks"; mkdir -p "$work/chunks"
    split -l "$PYPI_CHUNK" -d -a 4 "$todo" "$work/chunks/c" 2>/dev/null || true
    i=0
    for chunk in "$work/chunks"/c*; do
        [ -s "$chunk" ] || continue
        i=$((i + 1))
        PYPI_JOBS="$PYPI_JOBS" python3 -I "$DATASET_DIR/fetch.py" --manifest "$chunk" \
            --lines "$work/lines.jsonl" --files "$work/files.jsonl" --jobs "$PYPI_JOBS" \
            --gone "$work/gone.tsv" --empty "$work/empty.tsv" \
            || die "chunk $i failed"
        ch_insert_file "$s_lines" "$work/lines.jsonl" JSONEachRow
        ch_insert_file "$s_files" "$work/files.jsonl" JSONEachRow
        rm -f "$work/lines.jsonl" "$work/files.jsonl"
        log "chunk $i of $(( (n + PYPI_CHUNK - 1) / PYPI_CHUNK )): $(printf "%'d" "$(ch_query "SELECT count() FROM \`$DB\`.\`$s_lines\`")") lines staged"
    done

    # Against the index, not against our own output: two tables written by the same pass agree
    # with each other even when both are wrong.
    ch_query "DROP TABLE IF EXISTS \`$DB\`.pypi_keys_expected"
    ch_query "CREATE TABLE \`$DB\`.pypi_keys_expected (name String, version String)
              ENGINE = MergeTree ORDER BY name SETTINGS disk = '$(dataset_disk)'"
    ch_insert_file pypi_keys_expected "$keys" TabSeparated
    # Three reasons a project can produce no rows, and only one of them is a problem:
    #
    #   GONE   the file host no longer serves the sdist. PyPI allows project deletion, and
    #          BigQuery's metadata snapshot is older than the fetch. Normal in quantity.
    #   EMPTY  the sdist downloaded and contained nothing. Legal, and PyPI has plenty.
    #   neither - this run did not read it and cannot say why. THAT is a short load.
    #
    # Counting only the first number, as this used to, cannot tell a registry that has
    # started refusing everything from one that is simply full of deleted projects.
    local gone_n
    for t in gone empty; do
        ch_query "DROP TABLE IF EXISTS \`$DB\`.pypi_keys_$t"
        ch_query "CREATE TABLE \`$DB\`.pypi_keys_$t (name String, version String)
                  ENGINE = MergeTree ORDER BY name SETTINGS disk = '$(dataset_disk)'"
        [ -s "$work/$t.tsv" ] && ch_insert_file "pypi_keys_$t" "$work/$t.tsv" TabSeparated
    done
    empty="$(ch_query "
        SELECT count() FROM \`$DB\`.pypi_keys_expected AS e
        LEFT ANTI JOIN (SELECT DISTINCT name, version FROM \`$DB\`.\`$s_files\`) AS f
        USING (name, version)")"
    gone_n="$(ch_query "SELECT count() FROM \`$DB\`.pypi_keys_gone")"
    unaccounted="$(ch_query "
        SELECT count() FROM \`$DB\`.pypi_keys_expected AS e
        LEFT ANTI JOIN (SELECT DISTINCT name, version FROM \`$DB\`.\`$s_files\`) AS f
        USING (name, version)
        LEFT ANTI JOIN \`$DB\`.pypi_keys_gone AS g USING (name, version)
        LEFT ANTI JOIN \`$DB\`.pypi_keys_empty AS z USING (name, version)")"
    ch_query "DROP TABLE IF EXISTS \`$DB\`.pypi_keys_expected"
    ch_query "DROP TABLE IF EXISTS \`$DB\`.pypi_keys_gone"
    ch_query "DROP TABLE IF EXISTS \`$DB\`.pypi_keys_empty"
    log "$empty of $total projects produced no rows: $gone_n gone from the file host, $unaccounted unaccounted for"
    [ "${unaccounted:-99999999}" -le "${PYPI_MAX_UNACCOUNTED:-2000}" ] \
        || die "$unaccounted projects were neither read, nor gone, nor empty; refusing to swap"
    # And a separate bound on `gone`, because a file host that has started refusing
    # everything would otherwise be fully "accounted for" and pass.
    python3 -I -c "
import sys
sys.exit(0 if int(sys.argv[1]) / max(int(sys.argv[2]), 1) < float(sys.argv[3]) else 1)
" "$gone_n" "$total" "${PYPI_MAX_GONE_SHARE:-0.25}" \
        || die "$gone_n of $total sdists are not served any more; that is too many to be deletions"

    log "building the project table from what was read"
    ch --query "INSERT INTO \`$DB\`.\`$s_projects\`
        SELECT p.name, p.version, p.total_versions, p.filename, p.size,
               toDateTime(p.upload_time), p.requires_python, p.license, p.summary,
               p.home_page, p.author,
               ifNull(f.files, 0), ifNull(f.text_files, 0), ifNull(f.lines, 0), ifNull(f.bytes, 0)
        FROM input('name String, version String, total_versions UInt32, filename String,
                    size UInt32, upload_time UInt32, requires_python String, license String,
                    summary String, home_page String, author String') AS p
        LEFT JOIN (
            SELECT name, version, count() AS files, countIf(skipped = '') AS text_files,
                   sum(lines) AS lines, sum(size) AS bytes
            FROM \`$DB\`.\`$s_files\` GROUP BY name, version
        ) AS f ON f.name = p.name AND f.version = p.version
        FORMAT JSONEachRow" < "$rows"

    replace_from_staging pypi_lines "$s_lines"
    replace_from_staging pypi_files "$s_files"
    replace_from_staging pypi_projects "$s_projects"
    log "loaded $(printf "%'d" "$(table_rows pypi_lines)") lines from $(table_rows pypi_projects) projects"
}
