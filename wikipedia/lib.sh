# Every page of every Wikipedia, in every language and every namespace.
#
# https://dumps.wikimedia.org/ - text is CC BY-SA 4.0, see the README.
#
# 364 open Wikipedias, 148 GB compressed in 607 files. The unit of work is a FILE and not a
# wiki: the English `pages-meta-current` is split into 71 of them, and a run that stops has
# to resume where it stopped rather than at the start of 43 GB.
#
# Which run to take is per wiki. Wikimedia dumps the wikis on a rolling schedule, so at any
# moment some are mid-run; the loader walks the dated directories newest first and takes the
# first where `metacurrentdump` reports `done`. dumpstatus.json gives the file list and the
# sizes without a HEAD per file.
#
# WIKI_JOBS is 3. dumps.wikimedia.org rate-limits: six concurrent connections asking only for
# dumpstatus.json had 297 of 364 requests come back empty, which is the Foundation telling us
# what it thinks of that. Do not raise it.

WIKI_BASE="${WIKI_BASE:-https://dumps.wikimedia.org}"
WIKI_JOBS="${WIKI_JOBS:-3}"
WIKI_UA="${WIKI_UA:-ClickHouse public datasets (datasets@clickhouse.com)}"
WIKI_MAX_FAILS="${WIKI_MAX_FAILS:-20}"

wiki_fail_log()     { printf '%s/consecutive-fails' "$WORK_DIR"; }
wiki_blocked_mark() { printf '%s/blocked' "$WORK_DIR"; }

wiki_note_failure() {
    printf 'x\n' >> "$(wiki_fail_log)"
    local n; n="$(wc -c < "$(wiki_fail_log)" 2>/dev/null || echo 0)"
    if [ "$n" -ge "$WIKI_MAX_FAILS" ]; then
        : > "$(wiki_blocked_mark)"
        warn "$WIKI_MAX_FAILS downloads failed in a row ($1); stopping the run"
    fi
}

# wiki_list -> every open Wikipedia's database name, from the sitematrix.
#
# Not the dump index, which also lists wiktionaries, wikibooks, wikiquote, wikisource,
# wikinews, wikiversity and wikivoyage - 831 wikis where the Wikipedias are 364 - and lists
# closed and private ones besides.
wiki_list() {
    curl -fsS --max-time 180 -A "$WIKI_UA" \
         "https://meta.wikimedia.org/w/api.php?action=sitematrix&format=json&smtype=language" \
      | python3 -c "
import json,sys
m = json.load(sys.stdin)['sitematrix']
out = []
for k, v in m.items():
    if not k.isdigit(): continue
    for s in v.get('site', []):
        if s.get('code') == 'wiki' and not s.get('closed') and not s.get('private'):
            out.append(s['dbname'])
print('\n'.join(sorted(out)))" \
      || die "could not read the sitematrix"
}

# wiki_files <wiki> -> "<wiki> <date> <file> <size>" for the newest run that is done.
wiki_files() {
    local w="$1" dates d
    dates="$(curl -fsS --max-time 120 -A "$WIKI_UA" "$WIKI_BASE/$w/" 2>/dev/null \
             | grep -oE '2[0-9]{7}/' | tr -d / | sort -ru)"
    for d in $dates; do
        curl -fsS --max-time 120 -A "$WIKI_UA" "$WIKI_BASE/$w/$d/dumpstatus.json" 2>/dev/null \
          | python3 -c "
import json,sys
try: j = json.load(sys.stdin)['jobs'].get('metacurrentdump', {})
except Exception: raise SystemExit(1)
if j.get('status') != 'done': raise SystemExit(1)
for name, f in sorted(j.get('files', {}).items()):
    print('$w', '$d', name, f['size'])
" && return 0
    done
    return 1
}

# wiki_one <wiki> <date> <file> - fetch one dump file, parse it, append it, record it.
wiki_one() {
    local w="$1" d="$2" f="$3" url bz tsv ns n bytes date_iso
    [ -e "$(wiki_blocked_mark)" ] && return 1
    [ "$(ch_query "SELECT count() FROM \`$DB\`.wikipedia_files FINAL
                   WHERE wiki = '$w' AND file = '$f'")" = 0 ] || return 0

    date_iso="${d:0:4}-${d:4:2}-${d:6:2}"
    url="$WIKI_BASE/$w/$d/$f"
    bz="$WORK_DIR/$f"; tsv="$WORK_DIR/$f.tsv"; ns="$WORK_DIR/$f.ns"
    if ! curl -fsS --max-time 7200 --retry 3 --retry-delay 20 \
              --speed-limit 10000 --speed-time 300 -A "$WIKI_UA" -o "$bz" "$url"; then
        rm -f "$bz"; warn "$w $f: download failed"
        wiki_note_failure "$w $f"; return 1
    fi

    # lbzip2, not bzcat: one core decompresses bzip2 at 7.7 MB/s and these are 148 GB.
    if ! lbzip2 -dc "$bz" 2>/dev/null \
         | python3 "$DATASET_DIR/convert.py" "$w" "$date_iso" "$ns" > "$tsv" 2>"$tsv.stats"; then
        rm -f "$bz" "$tsv" "$tsv.stats" "$ns"; warn "$w $f: parse failed"; return 1
    fi
    rm -f "$bz"
    [ -s "$tsv" ] || { rm -f "$tsv" "$tsv.stats" "$ns"; warn "$w $f: no pages parsed"; return 1; }

    if ! ch --max_insert_block_size=2048 --query \
            "INSERT INTO \`$DB\`.wikipedia FORMAT TSV" < "$tsv"; then
        rm -f "$tsv" "$tsv.stats" "$ns"; warn "$w $f: insert failed"; return 1
    fi
    # The siteinfo block is only in the first file of a split dump, so this is often absent.
    [ -s "$ns" ] && ch --query "INSERT INTO \`$DB\`.wikipedia_namespaces FORMAT TSV" < "$ns"

    n="$(sed -nE 's/.*pages=([0-9]+).*/\1/p' "$tsv.stats")"
    bytes="$(sed -nE 's/.*bytes=([0-9]+).*/\1/p' "$tsv.stats")"
    rm -f "$tsv" "$tsv.stats" "$ns"
    : > "$(wiki_fail_log)"
    ch_query "INSERT INTO \`$DB\`.wikipedia_files (wiki, dump_date, file, pages, text_bytes)
              VALUES ('$w', '$date_iso', '$f', ${n:-0}, ${bytes:-0})"
    log "$w $f: $(printf "%'d" "${n:-0}") pages"
}

# wiki_backfill - every file of every Wikipedia, smallest wiki first.
#
# Smallest first so that a run which is going to fail does so having loaded a hundred whole
# wikis rather than a third of the English one, and so that the shape of the data is visible
# early.
wiki_backfill() {
    local list todo w line
    mkdir -p "$WORK_DIR"
    rm -f "$(wiki_blocked_mark)" "$(wiki_fail_log)"
    list="$WORK_DIR/wikis.txt"; todo="$WORK_DIR/files.txt"
    if [ -n "${WIKI_ONLY:-}" ]; then
        printf '%s\n' $WIKI_ONLY > "$list"
    else
        wiki_list > "$list"
    fi
    [ -s "$list" ] || die "the sitematrix returned no wikis"
    log "$(grep -c . "$list") Wikipedia(s); resolving the newest complete dump of each"

    : > "$todo"
    while read -r w; do
        [ -n "$w" ] || continue
        if ! wiki_files "$w" >> "$todo" 2>/dev/null; then
            warn "$w: no completed metacurrentdump in any run"
        fi
        sleep "${WIKI_PAUSE:-0.3}"
    done < "$list"
    [ -s "$todo" ] || die "no dump files resolved"

    # Smallest file first; the size is the fourth field and the worker wants the first three.
    sort -k4 -n "$todo" > "$todo.sorted"
    log "$(grep -c . "$todo.sorted") file(s), $(awk '{s+=$4} END{printf "%.1f GB", s/1073741824}' "$todo.sorted") compressed, $WIKI_JOBS at a time"

    export DATASETS_NO_LOCK=1
    awk '{print $1, $2, $3}' "$todo.sorted" \
      | xargs -P "$WIKI_JOBS" -L1 "$SCRIPT_PATH" --file || true

    if [ -e "$(wiki_blocked_mark)" ]; then
        rm -f "$(wiki_blocked_mark)" "$(wiki_fail_log)"
        die "dumps.wikimedia.org stopped serving us. What is loaded is in wikipedia_files and
     the rest is untouched; re-run to continue - do not raise WIKI_JOBS."
    fi
    rm -f "$(wiki_fail_log)"
}
