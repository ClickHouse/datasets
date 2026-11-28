# Library of Congress MARC records: https://www.loc.gov/cds/products/marcDist.php
#
# MDSConnect is the open-access side of LC's MARC Distribution Service: "nearly 25 million MARC
# records, as distributed in the unabridged 2016 Retrospective file sets", free, in two encodings
# (MARC 21 binary in UTF-8, and MARCXML). LC's FAQ: "we encourage you to use the data for
# research, educational and development purposes. We also appreciate your attributing the Library
# of Congress as the source for the original records." The records are works of the US
# government. Each set's page lists its files; the binary UTF-8 ones are read here, because they
# are a third the size of the XML and the parser needs nothing but the standard library.
#
# Two traps in the listing, both measured 2026-11-28:
#   - the "combined" files are truncated. BooksAll.2016.combined.utf8.gz is exactly 2,147,483,648
#     bytes - 2 GiB, an upload limit somewhere - where its 43 parts add up to 3,074,197,217. The
#     parts are complete; the combined files are never read.
#   - the pages also list the 2014 retrospective, which the 2016 one supersedes, and a few links
#     that 404 (Subjects.2016.utf8.gz). Only `<set>.2016.partNN.utf8.gz` is taken.
#
# A snapshot: nothing in it changes, and LC sells the records made since by subscription only. So
# there is a populate and a monitor and no update.

LOC_BASE="https://www.loc.gov/cds"
LOC_UA="ClickHouse-datasets/1.0 (+https://github.com/ClickHouse/datasets)"
LOC_PAGES="books_all serials music maps visual_materials computer_files name_authorities subject_authorities classification"
# Parsing is single-threaded Python at about 8,000 records a second, so files are parsed side by
# side. Each worker also holds one insert open against the writer.
LOC_JOBS="${LOC_JOBS:-8}"

# loc_files -> "<file>\t<collection>\t<table>" for every 2016 part file, from LC's own listing
loc_files() {
    local p
    for p in $LOC_PAGES; do
        curl -fsS --max-time 120 --retry 5 --retry-all-errors -A "$LOC_UA" "$LOC_BASE/products/MDSConnect-$p.html" \
            || die "could not read the MDSConnect page for $p"
    done | grep -oE 'MDSConnect/[A-Za-z.]+\.2016\.part[0-9]+\.utf8\.gz' | sed 's|^MDSConnect/||' | sort -u \
      | while read -r f; do
            local c="${f%%.2016.*}"
            case "$c" in
                Names|Subjects) printf '%s\t%s\t%s\n' "$f" "$c" loc_marc_authorities ;;
                Class)          printf '%s\t%s\t%s\n' "$f" "$c" loc_marc_classification ;;
                *)              printf '%s\t%s\t%s\n' "$f" "$c" loc_marc_bibliographic ;;
            esac
        done
}

loc_format() {
    case "$1" in
        loc_marc_authorities)    echo authority ;;
        loc_marc_classification) echo classification ;;
        *)                       echo bibliographic ;;
    esac
}

LOC_FIELDS="fields Array(Tuple(tag String, ind1 String, ind2 String, subfields Array(Tuple(code String, value String))))"
LOC_COMMON="collection String, control_number String, control_number_identifier String,
    latest_transaction Nullable(DateTime), leader String, record_status String, record_type String,
    lccn String, $LOC_FIELDS"

# loc_select <table> -> "<input structure>\n<SELECT over the stdin table>"
loc_structure() {
    case "$1" in
        loc_marc_bibliographic) echo "$LOC_COMMON, bibliographic_level String, isbn Array(String),
            issn Array(String), oclc Array(String), title String, responsibility String, author String,
            edition String, place String, publisher String, date_text String, date_type String,
            date1 String, date2 String, country String, language String, extent String,
            lc_call_number String, dewey String, subjects Array(String), series Array(String)" ;;
        loc_marc_authorities) echo "$LOC_COMMON, heading_tag String, heading_type String, heading String,
            see_from Array(String), see_also Array(String), sources Array(String)" ;;
        loc_marc_classification) echo "$LOC_COMMON, class_number String, caption String, hierarchy Array(String)" ;;
    esac
}
loc_select() {
    case "$1" in
        # date1 is coded with u for unknown digits ('19uu'); only a complete year becomes `year`.
        loc_marc_bibliographic) echo "SELECT *, toUInt16OrNull(date1) AS year FROM table" ;;
        *)                      echo "SELECT * FROM table" ;;
    esac
}

# loc_download <file> - until its size is what the server says
loc_download() {
    local f="$1" dir="$WORK_DIR/files" want tries=0
    mkdir -p "$dir"
    want="$(curl -fsSI --max-time 120 --retry 5 --retry-all-errors -A "$LOC_UA" "$LOC_BASE/downloads/MDSConnect/$f" \
            | tr -d '\r' | awk -F': ' 'tolower($1) == "content-length" {n = $2} END {print n}')"
    [ -n "$want" ] || die "$f: no Content-Length from LC"
    while [ ! -s "$dir/$f" ] || [ "$(stat -c %s "$dir/$f")" != "$want" ]; do
        [ "$tries" -lt 5 ] || die "$f: could not download it whole"
        tries=$((tries + 1))
        curl -fsS --retry 5 --retry-all-errors --speed-limit 2000 --speed-time 60 -A "$LOC_UA" \
             -C - -o "$dir/$f" "$LOC_BASE/downloads/MDSConnect/$f" || sleep 30
    done
    echo "$want"
}

# loc_load_file <table> <staging> <file> <collection> - one worker: parse, insert, record counts
loc_load_file() {
    local t="$1" staging="$2" f="$3" c="$4" qid
    qid="loc_marc-$staging-${f//./_}"
    # Parser and insert in one pipeline under pipefail: a parser that dies part-way fails the
    # insert's exit status even though the insert itself saw a clean end of input.
    # The .inserted file is written only when both halves succeeded; its absence is how the
    # caller learns that a worker failed.
    python3 -I "$DATASET_DIR/parse-marc.py" "$(loc_format "$t")" "$c" "$WORK_DIR/files/$f" "$WORK_DIR/counts/$f" \
        | INSERT_QUERY_ID="$qid" ch_insert_local "$staging" "$(loc_select "$t")" \
              --input-format JSONEachRow --structure "$(loc_structure "$t")" \
              --input_format_skip_unknown_fields 1 --input_format_json_named_tuples_as_objects 0
    printf '%s\t%s\n' "$(inserted_rows "$qid")" "$qid" > "$WORK_DIR/counts/$f.inserted"
}

# loc_load_table <table> <files list> - builds the whole table in staging and swaps it in
loc_load_table() {
    local t="$1" list="$2" staging f c bytes n=0 parsed=0 bad=0 inserted=0 rows rp rb ri
    local missing
    missing="$(awk -F'\t' -v t="$t" '$3 == t {print $1}' "$list" | while read -r f; do
                   [ "$(ch_query "SELECT count() FROM \`$DB\`.loc_marc_files FINAL WHERE file = '$f' AND target = '$t'")" != 0 ] || echo "$f"
               done)"
    if [ -z "$missing" ]; then log "$t: every file already loaded"; return 0; fi
    log "$t: $(grep -c . <<<"$missing") of $(awk -F'\t' -v t="$t" '$3 == t' "$list" | wc -l) files not loaded; rebuilding it whole"

    rm -rf "$WORK_DIR/counts"; mkdir -p "$WORK_DIR/counts"
    : > "$WORK_DIR/bytes.$t"
    staging="$(create_staging "$t")"
    while IFS=$'\t' read -r f c _; do
        bytes="$(loc_download "$f")"
        printf '%s\t%s\n' "$f" "$bytes" >> "$WORK_DIR/bytes.$t"
        loc_load_file "$t" "$staging" "$f" "$c" &
        n=$((n + 1))
        # At most LOC_JOBS at once. Exit statuses are not collected here - `wait <pid>` on a job
        # `wait -n` has already reaped answers 127 - success is judged by each worker's files.
        while [ "$(jobs -rp | wc -l)" -ge "$LOC_JOBS" ]; do wait -n || true; done
    done < <(awk -F'\t' -v t="$t" '$3 == t' "$list")
    wait || true

    # Three counts that must agree: what the parser read, what query_log says each insert wrote,
    # and what the staging table holds.
    while IFS=$'\t' read -r f c _; do
        [ -s "$WORK_DIR/counts/$f" ] || die "$f: the parser left no count; it did not finish"
        [ -s "$WORK_DIR/counts/$f.inserted" ] || die "$f: its insert did not finish"
        read -r rp rb _ < "$WORK_DIR/counts/$f"
        read -r ri _ < "$WORK_DIR/counts/$f.inserted"
        [ "$rp" = "$ri" ] || die "$f: parsed $rp records, the insert wrote $ri"
        parsed=$((parsed + rp)); bad=$((bad + rb)); inserted=$((inserted + ri))
    done < <(awk -F'\t' -v t="$t" '$3 == t' "$list")
    rows="$(table_rows "$staging")"
    [ "$rows" = "$parsed" ] || die "$t: parsed $parsed records, staging holds $rows"
    [ "$bad" -le "$((parsed / 10000))" ] || die "$t: $bad malformed records of $parsed; the parser is wrong, not the data"
    replace_from_staging "$t" "$staging"

    # After the swap: a crash before this costs a rebuild, never a double count.
    while IFS=$'\t' read -r f c _; do
        read -r rp rb _ < "$WORK_DIR/counts/$f"
        bytes="$(awk -F'\t' -v f="$f" '$1 == f {print $2}' "$WORK_DIR/bytes.$t")"
        ch_query "INSERT INTO \`$DB\`.loc_marc_files VALUES ('$f', '$c', '$t', $bytes, $rp, $rb, now())"
        rm -f "$WORK_DIR/files/$f"
    done < <(awk -F'\t' -v t="$t" '$3 == t' "$list")
    log "$t: $(printf "%'d" "$rows") records from $n files ($bad malformed, skipped)"
}

loc_run() {
    local list="$WORK_DIR/files.tsv" t
    loc_files > "$list"
    # 44 BooksAll parts and 40 Names parts in 2016 alone; far fewer means the page changed shape.
    [ "$(wc -l < "$list")" -ge 100 ] || die "only $(wc -l < "$list") files found in LC's listing"
    for t in ${LOC_TABLES:-loc_marc_classification loc_marc_authorities loc_marc_bibliographic}; do
        loc_load_table "$t" "$list"
    done
}
