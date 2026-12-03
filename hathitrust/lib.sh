# HathiTrust Hathifiles: https://www.hathitrust.org/member-libraries/resources-for-librarians/data-resources/hathifiles/
#
# One tab-separated line per volume in the HathiTrust Digital Library. A full file appears on the
# first of each month and a daily file of the records that changed; hathi_file_list.json lists
# both with their sizes. Only the full file is read: the daily ones carry changed records but not
# withdrawn ones, so applying them would keep volumes HathiTrust no longer has, and the full file
# is the only form that says what the collection is. A month's lag is the price.
#
# License: HathiTrust's Metadata Sharing and Use Policy - third parties "are free to harvest (for
# example, through our OAI feed or the HathiFiles), modify and/or redistribute the metadata", and
# what HathiTrust itself contributes is CC0.
#
# The website is behind a Cloudflare challenge; /files/hathifiles/ is not, and is the path
# HathiTrust documents for machines. One download a month.

HT_BASE="https://www.hathitrust.org/files/hathifiles"
HT_UA="ClickHouse-datasets/1.0 (+https://github.com/ClickHouse/datasets)"

# The 26 columns, in order, as hathi_field_list.txt names them. Every one is read as a String and
# converted below: inference guessed DateTime for a column and died 157,893 rows in.
HT_COLUMNS="htid access rights ht_bib_key description source source_bib_num oclc_num isbn issn lccn title imprint rights_reason_code rights_timestamp us_gov_doc_flag rights_date_used pub_place lang bib_fmt collection_code content_provider_code responsible_entity_code digitization_agent_code access_profile_code author"

# ht_latest -> "<file>\t<bytes>" of the newest full file
ht_latest() {
    curl -fsS --max-time 120 --retry 5 --retry-all-errors -A "$HT_UA" "$HT_BASE/hathi_file_list.json" \
        | python3 -I -c '
import json, sys
full = sorted((f for f in json.load(sys.stdin) if f.get("full")), key=lambda f: f["filename"])
print(full[-1]["filename"] + "\t" + str(full[-1]["size"]))'
}

# The layout is checked against HathiTrust's own field list rather than assumed: TSVRaw is
# positional, and an added or reordered column would shift every value after it without an error.
ht_check_fields() {
    local got
    got="$(curl -fsS --max-time 120 --retry 5 --retry-all-errors -A "$HT_UA" "$HT_BASE/hathi_field_list.txt" | tr -d '\r' | tr '\t' ' ' | sed 's/ *$//')"
    [ "$got" = "$HT_COLUMNS" ] || die "hathi_field_list.txt has changed: $got"
}

# Lists are comma-separated in one field ('8081281584,9788081281587').
ht_list() { echo "arrayFilter(x -> x != '', arrayMap(x -> trimBoth(x), splitByChar(',', $1)))"; }

ht_select() {
    local f="$1" structure
    structure="$(for c in $HT_COLUMNS; do printf '%s String, ' "$c"; done | sed 's/, $//')"
    cat <<EOF
SELECT
    htid, access, rights,
    toUInt64(ht_bib_key) AS ht_bib_key,
    description, source, source_bib_num,
    $(ht_list oclc_num) AS oclc_num,
    $(ht_list isbn) AS isbn,
    $(ht_list issn) AS issn,
    $(ht_list lccn) AS lccn,
    title, imprint, rights_reason_code,
    parseDateTime(rights_timestamp, '%Y-%m-%d %H:%i:%s') AS rights_timestamp,
    us_gov_doc_flag = '1' AS us_gov_doc_flag,
    toUInt16(rights_date_used) AS rights_date_used,
    trimRight(pub_place) AS pub_place,
    trimRight(lang) AS lang,
    bib_fmt, collection_code, content_provider_code, responsible_entity_code,
    digitization_agent_code, access_profile_code, author
FROM file('$f', TSVRaw, '$structure')
EOF
}

ht_have() {
    [ "$(ch_query "SELECT count() FROM \`$DB\`.hathitrust_snapshots FINAL WHERE file = '$1'")" != 0 ]
}

ht_run() {
    local f bytes dir staging qid read rows prev
    IFS=$'\t' read -r f bytes < <(ht_latest)
    [ -n "$f" ] && [ -n "$bytes" ] || die "could not read hathi_file_list.json"
    if ht_have "$f" && [ "${HT_FORCE:-0}" != 1 ]; then
        log "$f already loaded; nothing to do"
        return 0
    fi
    ht_check_fields
    dir="$WORK_DIR/download"
    mkdir -p "$dir"
    [ ! -s "$dir/$f" ] || [ "$(stat -c %s "$dir/$f")" = "$bytes" ] || [ "$(stat -c %s "$dir/$f")" -lt "$bytes" ] || rm -f "$dir/$f"
    log "downloading $f ($(numfmt --to=iec "$bytes")B)"
    local tries=0
    while [ ! -s "$dir/$f" ] || [ "$(stat -c %s "$dir/$f")" != "$bytes" ]; do
        [ "$tries" -lt 5 ] || die "$f: could not download it whole"
        tries=$((tries + 1))
        curl -fsS --retry 5 --retry-all-errors --speed-limit 2000 --speed-time 60 -A "$HT_UA" \
             -C - -o "$dir/$f" "$HT_BASE/$f" || sleep 30
    done

    staging="$(create_staging hathitrust_volumes)"
    qid="hathitrust-${f%%.*}-$(date -u +%s)"
    INSERT_QUERY_ID="$qid" ch_insert_local "$staging" "$(ht_select "$dir/$f")" --input_format_parallel_parsing 1
    read="$(inserted_rows "$qid")"
    rows="$(table_rows "$staging")"
    [ "$rows" = "$read" ] || die "query_log says $read rows were inserted, staging holds $rows"
    # The collection has grown every month since 2008 and withdrawals are a trickle. A file with
    # far fewer volumes than the table it would replace is broken.
    prev="$(table_rows hathitrust_volumes)"
    [ "$rows" -ge "$(( prev * 95 / 100 ))" ] || [ "${HT_FORCE_SHRINK:-0}" = 1 ] \
        || die "$rows volumes against $prev in the table; refusing to replace it (HT_FORCE_SHRINK=1 to override)"
    [ "$rows" -ge "${HT_MIN_ROWS:-18000000}" ] || die "only $rows volumes; refusing to replace the table"
    replace_from_staging hathitrust_volumes "$staging"
    ch_query "INSERT INTO \`$DB\`.hathitrust_snapshots VALUES
              ('$f', toDate('$(sed -E 's/^hathi_full_([0-9]{4})([0-9]{2})([0-9]{2}).*/\1-\2-\3/' <<<"$f")'), $bytes, $rows, now())"
    rm -f "$dir/$f"
    log "loaded $(printf "%'d" "$rows") volumes from $f"
}
