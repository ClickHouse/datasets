# RubyGems: every line of every gem, at its newest live version.
#
# 198,022 gems with a live version out of 198,077 - the other 55 have had every version yanked.
# Roughly 50 GB of .gem archives.
#
# The index is `https://index.rubygems.org/versions`, 24.7 MB, and it is an APPEND-ONLY LOG
# rather than a snapshot. See parse_index.py: reading it as a snapshot gets the wrong version
# for every gem published since the file was last rebuilt, which is most of the interesting ones.
#
# RUBYGEMS_MIRROR is rubygems.org itself, whose downloads are CDN-fronted; there is no separate
# mirror meant for bulk reads. Six at a time and no more.

RUBYGEMS_INDEX="${RUBYGEMS_INDEX:-https://index.rubygems.org/versions}"
RUBYGEMS_MIRROR="${RUBYGEMS_MIRROR:-https://rubygems.org}"
RUBYGEMS_UA="${RUBYGEMS_UA:-ClickHouse public datasets (datasets@clickhouse.com)}"
export RUBYGEMS_MIRROR RUBYGEMS_UA
RUBYGEMS_JOBS="${RUBYGEMS_JOBS:-6}"
RUBYGEMS_CHUNK="${RUBYGEMS_CHUNK:-1000}"

RUBYGEMS_TABLES=(rubygems_gems rubygems_files rubygems_lines)

rubygems_fingerprint() {
    python3 -c "
import json, sys
for line in open(sys.argv[1], encoding='utf-8'):
    d = json.loads(line)
    print(d['name'] + '\t' + d['version'])
" "$1" | chl --query "SELECT groupBitXor(cityHash64(c1, c2)) FROM table" \
             --input-format TabSeparated --structure 'c1 String, c2 String' --output-format TSVRaw
}

rubygems_live_fingerprint() {
    table_exists rubygems_gems || { echo 0; return; }
    ch_query "SELECT ifNull(groupBitXor(cityHash64(name, version)), 0)
              FROM \`$DB\`.rubygems_gems WHERE lines > 0"
}

rubygems_run() {
    local work="$WORK_DIR" idx="$WORK_DIR/versions" rows="$WORK_DIR/gems.jsonl"
    local man="$WORK_DIR/manifest.jsonl" todo="$WORK_DIR/todo.jsonl"
    local have="$WORK_DIR/have.txt" keys="$WORK_DIR/keys.tsv"
    local s_lines s_files s_gems chunk n i total empty unaccounted

    mkdir -p "$work"
    log "fetching the compact index"
    curl -fsS --max-time 600 -A "$RUBYGEMS_UA" "$RUBYGEMS_INDEX" -o "$idx" \
        || die "could not fetch $RUBYGEMS_INDEX"
    python3 "$DATASET_DIR/parse_index.py" "$idx" --rows "$rows" --manifest "$man" >&2
    python3 -c "
import json, sys
k = open(sys.argv[2], 'w', encoding='utf-8')
for line in open(sys.argv[1], encoding='utf-8'):
    d = json.loads(line)
    k.write(d['name'] + '\t' + d['version'] + '\n')
" "$man" "$keys"
    total="$(grep -c . "$man")"

    if [ -n "${RUBYGEMS_LIMIT:-}" ]; then
        warn "RUBYGEMS_LIMIT=$RUBYGEMS_LIMIT: loading a sample, not the dataset"
        for f in "$man" "$rows" "$keys"; do head -n "$RUBYGEMS_LIMIT" "$f" > "$f.tmp" && mv "$f.tmp" "$f"; done
        total="$RUBYGEMS_LIMIT"
    fi

    if [ "$(rubygems_fingerprint "$man")" = "$(rubygems_live_fingerprint)" ] && [ "${RUBYGEMS_FORCE:-0}" != 1 ]; then
        log "the index is unchanged since the last load; nothing to do"
        return 0
    fi

    s_lines="$(resume_staging rubygems_lines "$keys" rubygems_lines_staging)"
    s_files="$(resume_staging rubygems_files "$keys" rubygems_files_staging)"
    s_gems="$(create_staging rubygems_gems)"

    ch_query "SELECT DISTINCT name FROM \`$DB\`.\`$s_files\`" > "$have" 2>/dev/null || : > "$have"
    if [ -s "$have" ]; then
        log "resuming: $(grep -c . "$have") gem(s) already staged"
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
    log "$n of $total gem(s) to fetch, $RUBYGEMS_JOBS at a time"
    rm -rf "$work/chunks"; mkdir -p "$work/chunks"
    split -l "$RUBYGEMS_CHUNK" -d -a 4 "$todo" "$work/chunks/c" 2>/dev/null || true
    i=0
    for chunk in "$work/chunks"/c*; do
        [ -s "$chunk" ] || continue
        i=$((i + 1))
        RUBYGEMS_JOBS="$RUBYGEMS_JOBS" python3 "$DATASET_DIR/fetch.py" --manifest "$chunk" \
            --lines "$work/lines.jsonl" --files "$work/files.jsonl" --jobs "$RUBYGEMS_JOBS" \
            --empty "$work/empty.tsv" \
            || die "chunk $i failed"
        ch_insert_file "$s_lines" "$work/lines.jsonl" JSONEachRow
        ch_insert_file "$s_files" "$work/files.jsonl" JSONEachRow
        rm -f "$work/lines.jsonl" "$work/files.jsonl"
        log "chunk $i of $(( (n + RUBYGEMS_CHUNK - 1) / RUBYGEMS_CHUNK )): $(printf "%'d" "$(ch_query "SELECT count() FROM \`$DB\`.\`$s_lines\`")") lines staged"
    done

    # Against the index, not against our own output.
    ch_query "DROP TABLE IF EXISTS \`$DB\`.rubygems_keys_expected"
    ch_query "CREATE TABLE \`$DB\`.rubygems_keys_expected (name String, version String)
              ENGINE = MergeTree ORDER BY name SETTINGS disk = '$(dataset_disk)'"
    ch_insert_file rubygems_keys_expected "$keys" TabSeparated
    # About 1% of RubyGems is published with an EMPTY data.tar.gz - 1,941 of 198,022 on
    # 2026-11-23, and 25 of 25 sampled were confirmed empty upstream rather than unread. Those
    # are not a short load, so they are subtracted: fetch.py records every gem it downloaded
    # cleanly and found nothing in, and what remains is the count of index entries this run
    # neither read nor saw empty. That is the number worth refusing on.
    ch_query "DROP TABLE IF EXISTS \`$DB\`.rubygems_keys_empty"
    ch_query "CREATE TABLE \`$DB\`.rubygems_keys_empty (name String, version String)
              ENGINE = MergeTree ORDER BY name SETTINGS disk = '$(dataset_disk)'"
    [ -s "$work/empty.tsv" ] && ch_insert_file rubygems_keys_empty "$work/empty.tsv" TabSeparated
    empty="$(ch_query "
        SELECT count() FROM \`$DB\`.rubygems_keys_expected AS e
        LEFT ANTI JOIN (SELECT DISTINCT name, version FROM \`$DB\`.\`$s_files\`) AS f
        USING (name, version)")"
    unaccounted="$(ch_query "
        SELECT count() FROM \`$DB\`.rubygems_keys_expected AS e
        LEFT ANTI JOIN (SELECT DISTINCT name, version FROM \`$DB\`.\`$s_files\`) AS f
        USING (name, version)
        LEFT ANTI JOIN \`$DB\`.rubygems_keys_empty AS z USING (name, version)")"
    ch_query "DROP TABLE IF EXISTS \`$DB\`.rubygems_keys_expected"
    ch_query "DROP TABLE IF EXISTS \`$DB\`.rubygems_keys_empty"
    log "$empty of $total gems produced no rows; $unaccounted of those are unaccounted for"
    [ "${unaccounted:-999999}" -le "${RUBYGEMS_MAX_EMPTY:-2500}" ] \
        || die "$unaccounted gems were neither read nor found empty; the load is short, refusing to swap"

    log "building the gem table from what was read"
    ch --query "INSERT INTO \`$DB\`.\`$s_gems\`
        SELECT g.name, g.version, g.total_versions, g.yanked_versions,
               ifNull(f.files, 0), ifNull(f.text_files, 0), ifNull(f.lines, 0), ifNull(f.bytes, 0)
        FROM input('name String, version String, total_versions UInt32, yanked_versions UInt32,
                    files UInt32, text_files UInt32, lines UInt64, bytes UInt64') AS g
        LEFT JOIN (
            SELECT name, version, count() AS files, countIf(skipped = '') AS text_files,
                   sum(lines) AS lines, sum(size) AS bytes
            FROM \`$DB\`.\`$s_files\` GROUP BY name, version
        ) AS f ON f.name = g.name AND f.version = g.version
        FORMAT JSONEachRow" < "$rows"

    replace_from_staging rubygems_lines "$s_lines"
    replace_from_staging rubygems_files "$s_files"
    replace_from_staging rubygems_gems "$s_gems"
    log "loaded $(printf "%'d" "$(table_rows rubygems_lines)") lines from $(table_rows rubygems_gems) gems"
}
