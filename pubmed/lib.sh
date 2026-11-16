# PubMed, from NCBI's own FTP tree: https://ftp.ncbi.nlm.nih.gov/pubmed/
#
# Two directories and one numbering. `baseline/` is the annual snapshot - 1,334 files of 30,000
# citations each for 2026, about 25 GB gzipped - and `updatefiles/` continues the same numbering
# with a file a day for the rest of the year, carrying new citations, revisions of old ones and
# withdrawals. A file is therefore identified by its name alone and is loaded exactly once,
# whichever directory it came from; the ledger records which.
PUBMED_BASE="${PUBMED_BASE:-https://ftp.ncbi.nlm.nih.gov/pubmed}"

# Four at a time against a government FTP mirror that serves the whole world. The work is
# nearly all parsing rather than waiting - a file takes 15 seconds of CPU to parse and a couple
# to fetch - so more workers would buy little and cost NCBI more. Do not raise it.
PUBMED_JOBS="${PUBMED_JOBS:-4}"

PUBMED_UA="ClickHouse public datasets (datasets@clickhouse.com)"

# pubmed_available <baseline|updatefiles> -> every XML file that directory publishes, in order.
#
# This dies rather than returning nothing: an empty listing and a complete load look identical
# downstream - both leave no pending files - so a directory that stops answering would end the
# run reporting success.
pubmed_available() {
    local dir="$1" html
    html="$(curl -fsS --max-time 180 -A "$PUBMED_UA" "$PUBMED_BASE/$dir/")" \
        || die "could not list $PUBMED_BASE/$dir/ - NCBI is not serving us"
    printf '%s' "$html" | grep -oE 'pubmed[0-9]+n[0-9]+\.xml\.gz' | sort -u
}

# pubmed_loaded -> the files already in the ledger.
pubmed_loaded() {
    ch_query "SELECT file FROM \`$DB\`.pubmed_files FINAL ORDER BY file FORMAT TSV" 2>/dev/null || true
}

# pubmed_last_modified <dir> <file> -> the date NCBI published it, as YYYY-MM-DD.
#
# This is what a withdrawal is stamped with. pubmed is a ReplacingMergeTree versioned by
# date_revised, so a tombstone needs a date that sorts where the deletion actually happened:
# stamp them all with today and a citation deleted in March and reissued in June would stay
# dead for ever.
pubmed_last_modified() {
    local lm
    lm="$(curl -fsSI --max-time 120 -A "$PUBMED_UA" "$PUBMED_BASE/$1/$2" \
          | sed -n -E 's/^[Ll]ast-[Mm]odified: *(.*)/\1/p' | tr -d '\r' | tail -1)"
    [ -n "$lm" ] && date -u -d "$lm" +%Y-%m-%d 2>/dev/null || date -u +%Y-%m-%d
}

# pubmed_load_file <baseline|updatefiles> <file>
pubmed_load_file() {
    local dir="$1" name="$2"
    local gz="$WORK_DIR/$name" prefix="$WORK_DIR/${name%.xml.gz}"
    local cq="pubmed-c-$name" rq="pubmed-r-$name"

    # Whatever an interrupted attempt at this file left behind, before writing it again. The
    # ledger row is written last, so a run that lost the writer in between leaves rows nobody
    # counted and a file that still looks pending; the query ids are a pure function of the
    # file name so those parts can be named and dropped.
    drop_parts_of pubmed "$cq" 2>/dev/null || true
    drop_parts_of pubmed_references "$rq" 2>/dev/null || true

    FETCH_FORCE=1 fetch "$PUBMED_BASE/$dir/$name" "$gz" \
        || { warn "$name: could not be downloaded"; return 1; }
    local bytes; bytes="$(stat -c %s "$gz")"

    local stats
    stats="$(python3 "$DATASET_DIR/parse.py" "$gz" "$prefix" "$(pubmed_last_modified "$dir" "$name")" 2>&1 >/dev/null)" \
        || { warn "$name: the parse failed: $(tail -2 <<<"$stats" | tr '\n' ' ')"
             rm -f "$gz" "$prefix".*.jsonl; return 1; }
    rm -f "$gz"
    local citations deletions references
    citations="$(sed -n -E 's/.*citations=([0-9]+).*/\1/p' <<<"$stats")"
    deletions="$(sed -n -E 's/.*deletions=([0-9]+).*/\1/p' <<<"$stats")"
    references="$(sed -n -E 's/.*references=([0-9]+).*/\1/p' <<<"$stats")"
    [ "${citations:-0}" -gt 0 ] || { warn "$name: parsed no citations"; rm -f "$prefix".*.jsonl; return 1; }

    if ! ch --query_id "$cq" --query "INSERT INTO \`$DB\`.pubmed FORMAT JSONEachRow" < "$prefix.citations.jsonl"; then
        warn "$name: the citation insert failed"
        drop_parts_of pubmed "$cq"; rm -f "$prefix".*.jsonl; return 1
    fi
    if [ "${references:-0}" -gt 0 ] \
       && ! ch --query_id "$rq" --query "INSERT INTO \`$DB\`.pubmed_references FORMAT JSONEachRow" < "$prefix.references.jsonl"; then
        warn "$name: the reference insert failed"
        drop_parts_of pubmed "$cq"; drop_parts_of pubmed_references "$rq"
        rm -f "$prefix".*.jsonl; return 1
    fi
    rm -f "$prefix".*.jsonl

    local loaded; loaded="$(inserted_rows "$cq")"
    ch_query "INSERT INTO \`$DB\`.pubmed_files (file, kind, citations, deletions, references, records_loaded, bytes)
              VALUES ('$name', '$([ "$dir" = baseline ] && echo baseline || echo update)',
                      $citations, ${deletions:-0}, ${references:-0}, ${loaded:-0}, $bytes)" >/dev/null
    log "$name: $(printf "%'d" "$citations") citations, $(printf "%'d" "${references:-0}") references"
}

# pubmed_backfill <baseline|updatefiles> - every file of that set the ledger does not have.
pubmed_backfill() {
    local dir="$1" todo="$WORK_DIR/todo-$1"
    comm -23 <(pubmed_available "$dir") <(pubmed_loaded) > "$todo"
    local n; n="$(grep -c . "$todo" || true)"
    if [ "${n:-0}" = 0 ]; then log "$dir: every file is already loaded"; rm -f "$todo"; return 0; fi
    log "$dir: $n file(s) to load, $PUBMED_JOBS at a time"
    export DATASETS_NO_LOCK=1
    xargs -P "$PUBMED_JOBS" -I{} "$SCRIPT_PATH" --unit "$dir" {} < "$todo" || true
    rm -f "$todo"
}
