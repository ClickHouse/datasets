# SEC Financial Statement Data Sets: every number in every US public company's filings.
# https://www.sec.gov/dera/data/financial-statement-data-sets
#
# One zip per quarter since 2009Q1, each holding four tab-separated files - sub (the filings),
# num (the numbers), pre (where each number appeared) and tag (what each element means). Public
# domain, no credentials, no registration. About 8 GB of zips and 220 million facts in total.
#
# The SEC wants to know who you are. Requests without a descriptive User-Agent carrying contact
# details get 403, and their published guidance asks for no more than ten requests a second. One
# file at a time, which is what SEC_JOBS=1 means and why it is not higher: the download is a
# couple of minutes a quarter and the parse is the slow part anyway.
#
# The files are not quite TSV, and the difference is 304 rows a quarter. The SEC calls them
# tab-delimited, and almost every row is. But a `segments` value that contains a tab is wrapped
# in double quotes CSV-style, and 2024Q1 has 304 of them - investment identifiers like
#   "InvestmentIdentifier=Ocular Therapeutix, Inc.,<TAB>Pharma-ceuticals, First Lien ...;"
# TabSeparatedRaw does no unquoting, sees the extra tab, and fails the whole file with "Tab found
# where line feed is expected"; plain TabSeparated would instead treat the backslashes that
# appear in tag.txt and pre.txt as escape introducers.
#
# CustomSeparated with a tab field delimiter and CSV escaping is the combination that is actually
# correct: it unquotes, so the embedded tab stays inside the field, and it does not touch
# backslashes. Verified against the whole of 2024Q1 - 3,428,694 records, exactly the line count.
# ClickHouse refuses CSV format with a tab delimiter outright, which is how you end up here.
#
# Every field is read as a string and converted explicitly. Inference reads a sample and commits,
# and these files are full of columns that are numeric for thousands of rows and then are not -
# `fy` is blank for some filers, `value` is blank for 3.6% of facts, `period` is occasionally
# absent. A column inferred from the first chunk and then contradicted fails the load a long way
# in, or worse, silently nulls a column it decided was a number.

# The format settings for every read below; see the note above. They are an array because the
# field delimiter is a tab and the row delimiter a newline, and both vanish if the expansion is
# ever left unquoted.
SEC_FMT=(--format_custom_field_delimiter=$'\t' --format_custom_escaping_rule=CSV
         --format_custom_row_before_delimiter= --format_custom_row_after_delimiter=$'\n'
         --format_custom_row_between_delimiter=)

SEC_BASE="${SEC_BASE:-https://www.sec.gov/files/dera/data/financial-statement-data-sets}"
SEC_FIRST_YEAR="${SEC_FIRST_YEAR:-2009}"
SEC_JOBS="${SEC_JOBS:-1}"
# The SEC asks for a User-Agent that identifies the requester. Overridable, but not empty.
SEC_UA="${SEC_UA:-ClickHouse public datasets (datasets@clickhouse.com)}"

sec_zip_url() { printf '%s/%s.zip' "$SEC_BASE" "$1"; }

# sec_quarters_available - every quarter from SEC_FIRST_YEAR to the one in progress.
#
# Listed rather than discovered: the SEC publishes no index of these files, and probing for the
# next one is a single HEAD that the loader does anyway when it tries to fetch it.
sec_quarters_available() {
    local y q now_y now_q
    now_y="$(date -u +%Y)"; now_q=$(( ($(date -u +%-m) - 1) / 3 + 1 ))
    for y in $(seq "$SEC_FIRST_YEAR" "$now_y"); do
        for q in 1 2 3 4; do
            [ "$y" = "$now_y" ] && [ "$q" -gt "$now_q" ] && break
            printf '%sq%s\n' "$y" "$q"
        done
    done
}

sec_quarters_loaded() {
    ch_query "SELECT quarter FROM \`$DB\`.sec_financials_quarters FINAL ORDER BY quarter" 2>/dev/null
}

# sec_fetch <quarter> <dest zip> - 0 fetched, 1 not published yet, 2 a real failure.
#
# A quarter that does not exist yet is a 403 or 404 and is a normal answer near the present, not
# an error: the SEC publishes about a month after the quarter closes.
sec_fetch() {
    local q="$1" dest="$2" code
    code="$(curl -sS -o "$dest" -w '%{http_code}' -L --fail --max-time 1800 \
            -A "$SEC_UA" "$(sec_zip_url "$q")" 2>/dev/null)" || code="${code:-000}"
    case "$code" in
        200) [ -s "$dest" ] && return 0; rm -f "$dest"; return 2 ;;
        403|404) rm -f "$dest"; return 1 ;;
        *) rm -f "$dest"; return 2 ;;
    esac
}

# The four headers this loader was written against. The SEC has added columns over the years
# (`segments` arrived in 2021), which is fine - they are matched by name and an unknown one is
# ignored - but a rename or a removal would silently empty a column, so the prefix is checked.
SEC_HEAD_SUB="adsh	cik	name	sic"
SEC_HEAD_NUM="adsh	tag	version	ddate	qtrs	uom"
SEC_HEAD_PRE="adsh	report	line	stmt"
SEC_HEAD_TAG="tag	version	custom	abstract"

sec_check_header() {
    local f="$1" want="$2" n got
    n="$(awk -F'\t' '{print NF; exit}' <<<"$want")"
    got="$(head -1 "$f" | tr -d '\r' | cut -f1-"$n")"
    [ "$got" = "$want" ] || die "$(basename "$f"): header changed
  expected: $(tr '\t' ',' <<<"$want")
  found:    $(tr '\t' ',' <<<"$got")"
}

# qtrs, with a guard. The column is UInt8 and the source genuinely reaches 240 - a
# development-stage company reporting inception-to-date over sixty years - so the width is real
# but the headroom is 15. toUInt8OrZero on 256 would return 0, which does not mean "too big", it
# means "an instant": a cumulative figure would silently become a balance-sheet snapshot. throwIf
# costs nothing and turns that into a failed quarter with an explanation.
sec_qtrs() {
    printf "toUInt16(toUInt32OrZero(qtrs) + throwIf(toUInt32OrZero(qtrs) > 65535, 'qtrs exceeds 65535: widen sec_financials.qtrs to UInt32'))"
}

# A YYYYMMDD string to a Date32, or NULL. Written out rather than left to
# parseDateTimeBestEffort, which will cheerfully read '20231' or '0' as some date rather than
# refusing.
#
# Date32, and the reason is that toDateOrNull does not do what its name suggests. It returns
# NULL when the string is not a date, and silently SATURATES when the date is out of the type's
# range: '2201-03-31' becomes 2149-06-06 and '1967-05-31' becomes 1970-01-01, neither with any
# signal. Filers do typo the year - 22010331 for 20130331, 29120531 - and the SEC passes it
# through, so 145 facts were stored as 2149-06-06 and read as data. Date32 holds what was
# actually written, and a reader can see for themselves that it is wrong.
sec_date() {
    printf "if(match(%s, '^[0-9]{8}\$'), toDate32OrNull(concat(substring(%s,1,4),'-',substring(%s,5,2),'-',substring(%s,7,2))), NULL)" "$1" "$1" "$1" "$1"
}

sec_select_sub() {
    cat <<SQL
SELECT adsh, toUInt32OrZero(cik) AS cik, name, sic,
       countryba, stprba, cityba, zipba, bas1, bas2, baph,
       countryma, stprma, cityma, zipma, mas1, mas2,
       countryinc, stprinc, ein, former, changed, afs,
       wksi = '1' AS wksi, fye, form,
       ifNull($(sec_date period), toDate32('1970-01-01')) AS period,
       toUInt16OrZero(fy) AS fy, fp,
       ifNull($(sec_date filed), toDate32('1970-01-01')) AS filed,
       parseDateTimeBestEffortOrZero(accepted) AS accepted,
       prevrpt = '1' AS prevrpt, detail = '1' AS detail, instance,
       toUInt16OrZero(nciks) AS nciks, aciks
FROM file('$1', CustomSeparatedWithNames,
    'adsh String, cik String, name String, sic String, countryba String, stprba String,
     cityba String, zipba String, bas1 String, bas2 String, baph String, countryma String,
     stprma String, cityma String, zipma String, mas1 String, mas2 String, countryinc String,
     stprinc String, ein String, former String, changed String, afs String, wksi String,
     fye String, form String, period String, fy String, fp String, filed String,
     accepted String, prevrpt String, detail String, instance String, nciks String, aciks String')
WHERE adsh != ''
SQL
}

# num.txt. `segments` does not exist before 2021 and `footnote` has moved around, so both are
# read through a structure that names them and are empty where the file does not have them.
sec_select_num() {
    local f="$1" has_segments
    has_segments="$(head -1 "$f" | tr '\t' '\n' | grep -cx segments || true)"
    if [ "${has_segments:-0}" -gt 0 ]; then
        cat <<SQL
SELECT adsh, tag, version, ifNull($(sec_date ddate), toDate32('1970-01-01')) AS ddate,
       $(sec_qtrs) AS qtrs, uom, segments, coreg,
       if(trim(value) = '', NULL, toFloat64OrNull(value)) AS value, footnote
FROM file('$f', CustomSeparatedWithNames,
    'adsh String, tag String, version String, ddate String, qtrs String, uom String,
     segments String, coreg String, value String, footnote String')
WHERE adsh != '' AND tag != ''
SQL
    else
        cat <<SQL
SELECT adsh, tag, version, ifNull($(sec_date ddate), toDate32('1970-01-01')) AS ddate,
       $(sec_qtrs) AS qtrs, uom, '' AS segments, coreg,
       if(trim(value) = '', NULL, toFloat64OrNull(value)) AS value, footnote
FROM file('$f', CustomSeparatedWithNames,
    'adsh String, tag String, version String, ddate String, qtrs String, uom String,
     coreg String, value String, footnote String')
WHERE adsh != '' AND tag != ''
SQL
    fi
}

sec_select_pre() {
    cat <<SQL
SELECT adsh, toUInt16OrZero(report) AS report, toUInt16OrZero(line) AS line, stmt,
       inpth = '1' AS inpth, rfile, tag, version, plabel, negating = '1' AS negating
FROM file('$1', CustomSeparatedWithNames,
    'adsh String, report String, line String, stmt String, inpth String, rfile String,
     tag String, version String, plabel String, negating String')
WHERE adsh != '' AND tag != ''
SQL
}

sec_select_tag() {
    cat <<SQL
SELECT tag, version, custom = '1' AS custom, abstract = '1' AS abstract,
       datatype, iord, crdr, tlabel, doc
FROM file('$1', CustomSeparatedWithNames,
    'tag String, version String, custom String, abstract String, datatype String,
     iord String, crdr String, tlabel String, doc String')
WHERE tag != ''
SQL
}

# sec_insert <table> <select> <query id> <expected rows> -> prints rows inserted, empty on failure
#
# An expected count of zero skips the insert. 2009Q1 is a real quarter of this publication and
# every one of its four files is a header and nothing else - the XBRL mandate had not started -
# and an INSERT that selects no rows fails with NO_DATA_TO_INSERT rather than doing nothing. Left
# unhandled, the quarter fails on every run forever and never reaches the ledger, so the loader
# retries it each week for the rest of time.
sec_insert() {
    local t="$1" sel="$2" qid="$3" expected="${4:-1}"
    if [ "${expected:-0}" = 0 ]; then echo 0; return 0; fi
    if ! INSERT_QUERY_ID="$qid" ch_insert_local "$t" "$sel" "${SEC_FMT[@]}" --max_memory_usage 20000000000; then
        drop_parts_of "$t" "$qid"
        return 1
    fi
    inserted_rows "$qid"
}

# sec_load_quarter <quarter>
# One zip: fetched, unpacked, four inserts, one ledger row, everything deleted. All four inserts
# must succeed - a quarter with its numbers but not its submissions is a quarter whose numbers
# cannot be attributed to a company - so a failure undoes the ones that already landed.
sec_load_quarter() {
    local q="$1" zip dir stamp bytes
    zip="$WORK_DIR/$q.zip"; dir="$WORK_DIR/$q"
    stamp="$(date -u +%s)"

    case "$(sec_fetch "$q" "$zip"; echo $?)" in
        1) log "$q: not published yet"; return 0 ;;
        2) warn "$q: download failed"; return 1 ;;
    esac
    bytes="$(stat -c%s "$zip")"
    rm -rf "$dir"; mkdir -p "$dir"
    unzip -o -q "$zip" -d "$dir" || { warn "$q: could not unpack"; rm -rf "$dir" "$zip"; return 1; }
    rm -f "$zip"

    local f t n_sub n_num n_pre n_tag
    for f in sub num pre tag; do
        [ -f "$dir/$f.txt" ] || { warn "$q: $f.txt missing from the zip"; rm -rf "$dir"; return 1; }
    done
    sec_check_header "$dir/sub.txt" "$SEC_HEAD_SUB"
    sec_check_header "$dir/num.txt" "$SEC_HEAD_NUM"
    sec_check_header "$dir/pre.txt" "$SEC_HEAD_PRE"
    sec_check_header "$dir/tag.txt" "$SEC_HEAD_TAG"

    n_sub=$(( $(wc -l < "$dir/sub.txt") - 1 ))
    n_num=$(( $(wc -l < "$dir/num.txt") - 1 ))
    n_pre=$(( $(wc -l < "$dir/pre.txt") - 1 ))
    n_tag=$(( $(wc -l < "$dir/tag.txt") - 1 ))
    log "$q: $(numfmt --to=iec "$bytes") - $(printf "%'d" "$n_sub") filings, $(printf "%'d" "$n_num") facts"

    local l_sub l_num l_pre l_tag
    l_sub="$(sec_insert sec_financials_submissions  "$(sec_select_sub "$dir/sub.txt")" "sec-sub-$q-$stamp" "$n_sub")" \
        || { warn "$q: the submissions insert failed"; rm -rf "$dir"; return 1; }
    l_tag="$(sec_insert sec_financials_tags         "$(sec_select_tag "$dir/tag.txt")" "sec-tag-$q-$stamp" "$n_tag")" \
        || { warn "$q: the tags insert failed"; drop_parts_of sec_financials_submissions "sec-sub-$q-$stamp"; rm -rf "$dir"; return 1; }
    l_pre="$(sec_insert sec_financials_presentation "$(sec_select_pre "$dir/pre.txt")" "sec-pre-$q-$stamp" "$n_pre")" \
        || { warn "$q: the presentation insert failed"
             drop_parts_of sec_financials_submissions "sec-sub-$q-$stamp"
             drop_parts_of sec_financials_tags "sec-tag-$q-$stamp"; rm -rf "$dir"; return 1; }
    l_num="$(sec_insert sec_financials              "$(sec_select_num "$dir/num.txt")" "sec-num-$q-$stamp" "$n_num")" \
        || { warn "$q: the numbers insert failed"
             drop_parts_of sec_financials_submissions "sec-sub-$q-$stamp"
             drop_parts_of sec_financials_tags "sec-tag-$q-$stamp"
             drop_parts_of sec_financials_presentation "sec-pre-$q-$stamp"; rm -rf "$dir"; return 1; }
    rm -rf "$dir"

    # The counts must match the files. Not an approximation: every line of every file is a row,
    # the only ones dropped are those with an empty key, and there are none. A quarter that
    # loaded 90% of its facts would look completely normal in every query anyone writes.
    if [ "${l_sub:-0}" != "$n_sub" ] || [ "${l_num:-0}" != "$n_num" ] \
       || [ "${l_pre:-0}" != "$n_pre" ] || [ "${l_tag:-0}" != "$n_tag" ]; then
        warn "$q: short load - sub $l_sub/$n_sub, num $l_num/$n_num, pre $l_pre/$n_pre, tag $l_tag/$n_tag; undoing"
        drop_parts_of sec_financials_submissions  "sec-sub-$q-$stamp"
        drop_parts_of sec_financials_tags         "sec-tag-$q-$stamp"
        drop_parts_of sec_financials_presentation "sec-pre-$q-$stamp"
        drop_parts_of sec_financials              "sec-num-$q-$stamp"
        return 1
    fi

    ch_query "INSERT INTO \`$DB\`.sec_financials_quarters
              (quarter, bytes, sub_rows, num_rows, pre_rows, tag_rows,
               sub_loaded, num_loaded, pre_loaded, tag_loaded, loaded_at)
              VALUES ('$q', $bytes, $n_sub, $n_num, $n_pre, $n_tag,
                      $l_sub, $l_num, $l_pre, $l_tag, now())" >/dev/null
    log "$q: $(printf "%'d" "$l_num") facts loaded"
}
