# The CIA's FOIA reading room: a million declassified documents.
#
# https://archive.org/details/ciareadingroom - works of the US government, public domain.
# The CIA's own site serves the documents one page of search results at a time; the Internet
# Archive's mirror of the collection is the only bulk route there is.
#
# Two phases, and they are very different jobs.
#
#   index  1,003,512 catalogue rows from the Archive's bulk search API, which returns 10,000 items
#          a request with a cursor. A hundred requests, a couple of minutes.
#   text   the OCR of each document, one HTTP request each. A million requests is the price
#          and there is no way round it: the text lives in a per-item file. It is resumable
#          and it is slow, and CIA_TEXT_JOBS is 6 because archive.org is a charity.
#
# The index is loaded by populate. The text is only fetched when CIA_TEXT=1, so that a
# populate finishes in minutes and the long job is something you start deliberately.

CIA_UA="${CIA_UA:-ClickHouse public datasets (datasets@clickhouse.com)}"
CIA_TEXT_JOBS="${CIA_TEXT_JOBS:-6}"
CIA_TEXT_CHUNK="${CIA_TEXT_CHUNK:-500}"
cia_blocked_mark() { printf '%s/blocked' "$WORK_DIR"; }

# cia_load_index - the whole catalogue, replaced.
cia_load_index() {
    local tsv stage n
    tsv="$WORK_DIR/documents.tsv"; mkdir -p "$WORK_DIR"
    log "fetching the collection index"
    python3 "$DATASET_DIR/index.py" > "$tsv" 2>"$WORK_DIR/index.err" || { warn "$(tail -2 "$WORK_DIR/index.err")"; die "the index fetch failed"; }
    n="$(grep -c . "$tsv" || echo 0)"
    [ "$n" -gt 500000 ] || die "the index returned only $n items; the collection has about a million"
    stage="$(create_staging cia_documents)"
    ch --max_insert_block_size=65536 --query "INSERT INTO \`$DB\`.\`$stage\` FORMAT TSV" < "$tsv" \
        || { ch_query "DROP TABLE IF EXISTS \`$DB\`.\`$stage\`"; die "the index load failed"; }
    replace_from_staging cia_documents "$stage"
    rm -f "$tsv"
    log "index: $(printf "%'d" "$(table_rows cia_documents)") documents"
}

# cia_text_chunk <file> - fetch the OCR of a few hundred documents and insert them in one go.
#
# A chunk and not a document, for two reasons. A million separate INSERTs would be a million
# parts on an object-storage disk, where the file count is what costs; and a million
# `clickhouse client` process starts is its own day of CPU. Five hundred documents an insert
# makes it about two thousand.
#
# The HTTP status is read rather than discarded, because "the OCR is empty" and "the fetch
# failed" are the same empty string and must not be the same row. A 200 or a 404 is an answer
# - the item has text, or it has none - and is recorded so it is never fetched again. Anything
# else is a failure: no row is written, the document stays on the list, and a run of them
# stops the backfill. Without that, an archive.org outage would quietly fill the table with a
# million empty documents and nothing would say so.
cia_text_chunk() {
    local file="$1" out doc_id ident url code body n=0 fails=0
    [ -e "$(cia_blocked_mark)" ] && return 1
    out="$file.tsv"; : > "$out"
    while IFS=$'\t' read -r doc_id ident; do
        [ -n "$doc_id" ] || continue
        url="https://archive.org/download/$ident/${doc_id}_djvu.txt"
        body="$(curl -fsSL --max-time 180 --retry 2 --retry-delay 5 \
                -w '\n%{http_code}' -A "$CIA_UA" "$url" 2>/dev/null)" || body="${body:-}"
        code="${body##*$'\n'}"; body="${body%$'\n'*}"
        case "$code" in
            200) ;;
            404) body="" ;;
            *)   fails=$((fails + 1)); continue ;;
        esac
        printf '%s\t%s\t%s\n' "$doc_id" "${#body}" \
            "$(printf '%s' "$body" | sed -e 's/\\/\\\\/g' | tr '\t\n\r' '   ')" >> "$out"
        n=$((n + 1))
    done < "$file"

    # A chunk that failed outright is the signal; a few 503s among five hundred are not.
    if [ "$fails" -gt $(( $(grep -c . "$file") / 2 )) ] && [ "$fails" -gt 20 ]; then
        : > "$(cia_blocked_mark)"
        warn "$(basename "$file"): $fails of $(grep -c . "$file") fetches failed; stopping"
        rm -f "$out"; return 1
    fi
    if [ -s "$out" ]; then
        ch --max_insert_block_size=4096 --query \
           "INSERT INTO \`$DB\`.cia_document_text FORMAT TSV" < "$out" \
            || { rm -f "$out"; warn "$(basename "$file"): insert failed"; return 1; }
    fi
    rm -f "$out" "$file"
    [ "$fails" = 0 ] || warn "$(basename "$file"): $n loaded, $fails left for a later run"
}

# cia_text_backfill [<limit>] - every document with no text yet, in chunks.
cia_text_backfill() {
    local limit="${1:-0}" list dir n
    list="$WORK_DIR/text-todo.tsv"; dir="$WORK_DIR/chunks"
    mkdir -p "$WORK_DIR"; rm -rf "$dir"; mkdir -p "$dir"
    rm -f "$(cia_blocked_mark)"
    ch_query "SELECT d.doc_id, d.identifier FROM \`$DB\`.cia_documents AS d
              LEFT ANTI JOIN \`$DB\`.cia_document_text AS t ON t.doc_id = d.doc_id
              ORDER BY d.doc_date DESC
              $([ "$limit" -gt 0 ] && echo "LIMIT $limit") FORMAT TSV" > "$list"
    n="$(grep -c . "$list" || echo 0)"
    log "$n document(s) of text to fetch, $CIA_TEXT_JOBS at a time"
    [ "$n" -gt 0 ] || return 0
    split -l "${CIA_TEXT_CHUNK:-500}" -d -a 5 "$list" "$dir/c"
    rm -f "$list"
    export DATASETS_NO_LOCK=1
    find "$dir" -type f -name 'c*' | sort \
        | xargs -P "$CIA_TEXT_JOBS" -L1 "$DATASET_DIR/populate/run.sh" --text || true
    if [ -e "$(cia_blocked_mark)" ]; then
        rm -f "$(cia_blocked_mark)"
        log "text: $(printf "%'d" "$(table_rows cia_document_text)") documents so far"
        die "archive.org stopped serving us. What is loaded is in the table and the rest is
     untouched; re-run to continue - do not raise CIA_TEXT_JOBS."
    fi
    rm -rf "$dir"
    log "text: $(printf "%'d" "$(table_rows cia_document_text)") documents"
}
