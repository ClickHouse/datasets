# The CIA's FOIA reading room: a million declassified documents.
#
# https://archive.org/details/ciareadingroom - works of the US government, public domain.
# The CIA's own site serves the documents one page of search results at a time; the Internet
# Archive's mirror of the collection is the only bulk route there is.
#
# Two phases, and they are very different jobs.
#
#   index  1,003,512 catalogue rows from the Archive's scrape API, which returns 10,000 items
#          a request with a cursor. A hundred requests, a couple of minutes.
#   text   the OCR of each document, one HTTP request each. A million requests is the price
#          and there is no way round it: the text lives in a per-item file. It is resumable
#          and it is slow, and CIA_TEXT_JOBS is 6 because archive.org is a charity.
#
# The index is loaded by populate. The text is only fetched when CIA_TEXT=1, so that a
# populate finishes in minutes and the long job is something you start deliberately.

CIA_UA="${CIA_UA:-ClickHouse public datasets (datasets@clickhouse.com)}"
CIA_TEXT_JOBS="${CIA_TEXT_JOBS:-6}"

# cia_load_index - the whole catalogue, replaced.
cia_load_index() {
    local tsv stage n
    tsv="$WORK_DIR/documents.tsv"; mkdir -p "$WORK_DIR"
    log "scraping the collection index"
    python3 "$DATASET_DIR/index.py" > "$tsv" 2>"$WORK_DIR/index.err" || { warn "$(tail -2 "$WORK_DIR/index.err")"; die "the index scrape failed"; }
    n="$(grep -c . "$tsv" || echo 0)"
    [ "$n" -gt 500000 ] || die "the index returned only $n items; the collection has about a million"
    stage="$(create_staging cia_documents)"
    ch --max_insert_block_size=65536 --query "INSERT INTO \`$DB\`.\`$stage\` FORMAT TSV" < "$tsv" \
        || { ch_query "DROP TABLE IF EXISTS \`$DB\`.\`$stage\`"; die "the index load failed"; }
    replace_from_staging cia_documents "$stage"
    rm -f "$tsv"
    log "index: $(printf "%'d" "$(table_rows cia_documents)") documents"
}

# cia_text_one <doc_id> <identifier> - fetch one document's OCR and insert it.
#
# The file is <doc_id>_djvu.txt inside the item. A document with no OCR at all - a scan that
# produced nothing - is recorded with an empty text so that it is not fetched again.
cia_text_one() {
    local doc_id="$1" ident="$2" url body chars
    url="https://archive.org/download/$ident/${doc_id}_djvu.txt"
    body="$(curl -fsSL --max-time 180 --retry 3 --retry-delay 5 --retry-all-errors \
            -A "$CIA_UA" "$url" 2>/dev/null || true)"
    chars="${#body}"
    printf '%s\t%s\t%s\n' "$doc_id" "$chars" \
        "$(printf '%s' "$body" | sed -e 's/\\/\\\\/g' | tr '\t\n\r' '   ')" \
      | ch --query "INSERT INTO \`$DB\`.cia_document_text FORMAT TSV" || return 1
}

# cia_text_backfill [<limit>] - every document with no text yet.
cia_text_backfill() {
    local limit="${1:-0}" list
    list="$WORK_DIR/text-todo.tsv"; mkdir -p "$WORK_DIR"
    ch_query "SELECT d.doc_id, d.identifier FROM \`$DB\`.cia_documents AS d
              LEFT ANTI JOIN \`$DB\`.cia_document_text AS t ON t.doc_id = d.doc_id
              ORDER BY d.doc_date DESC
              $([ "$limit" -gt 0 ] && echo "LIMIT $limit") FORMAT TSV" > "$list"
    log "$(grep -c . "$list" || echo 0) document(s) of text to fetch, $CIA_TEXT_JOBS at a time"
    [ -s "$list" ] || return 0
    export DATASETS_NO_LOCK=1
    xargs -P "$CIA_TEXT_JOBS" -L1 "$DATASET_DIR/populate/run.sh" --text < "$list" || true
    log "text: $(printf "%'d" "$(table_rows cia_document_text)") documents"
}
