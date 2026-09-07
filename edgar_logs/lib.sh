# The SEC's EDGAR log file data sets: one zipped CSV per day, 2003-02-14 to 2017-06-30.
# https://www.sec.gov/data-research/sec-markets-data/edgar-log-file-data-sets
#
# The SEC requires a declared User-Agent and asks for no more than ten requests a second; one file a
# day is well inside that. There is no directory index, so the URLs are generated from the date.
EDGAR_BASE="https://www.sec.gov/dera/data/Public-EDGAR-log-file-data"
EDGAR_UA="${EDGAR_UA:-ClickHouse datasets project milovidov@clickhouse.com}"
EDGAR_FIRST_DAY="2003-02-14"
EDGAR_LAST_DAY="2017-06-30"

edgar_url() {   # edgar_url <YYYY-MM-DD>
    local d="$1" y q compact
    y="$(sql_scalar "toYear(toDate32('$d'))")"
    q="$(sql_scalar "toQuarter(toDate32('$d'))")"
    compact="$(sql_scalar "formatDateTime(toDate32('$d'), '%Y%m%d')")"
    printf '%s/%s/Qtr%s/log%s.zip' "$EDGAR_BASE" "$y" "$q" "$compact"
}

# edgar_load_day <table> <YYYY-MM-DD>: returns 2 when the SEC has no file for that day (they are
# missing for a scattering of days across the archive, and for weekends in some years).
edgar_load_day() {
    local t="$1" d="$2" url f
    if [ "$(ch_query "SELECT count() > 0 FROM \`$DB\`.\`$t\` WHERE time >= toDate('$d') AND time < toDate('$d') + 1")" = 1 ]; then
        return 3   # already loaded - the load resumes by asking the table, not a cursor file
    fi
    url="$(edgar_url "$d")"
    f="$WORK_DIR/day.zip"
    # A missing day and a broken connection are not the same thing, and treating both as "not
    # published" would silently drop a day that exists. Only 404 means the SEC never published it;
    # anything else is retried, and a run of failures stops the load rather than leaving a hole.
    # --http1.1 because sec.gov's HTTP/2 drops long transfers with PROTOCOL_ERROR.
    local code attempt=0
    while :; do
        code="$(curl -sS --http1.1 --max-time 1800 -A "$EDGAR_UA" -o "$f" -w '%{http_code}' "$url" || echo 000)"
        case "$code" in
            200) break ;;
            404) return 2 ;;
        esac
        attempt=$((attempt + 1))
        [ "$attempt" -lt 6 ] || die "$url: HTTP $code after $attempt attempts"
        log "$d: HTTP $code, retrying in $((attempt * 30))s"
        sleep $((attempt * 30))
    done
    # Everything is read as a String and cast here. The SEC's own inference is unstable across the
    # archive - `cik` and `size` are written as floats ("1608552.0") in some years and integers in
    # others - and CSVWithNames matches the declared structure by header name, so a reordered column
    # cannot silently land in the wrong field either.
    ch_insert_local "$t" "
        SELECT
            parseDateTimeBestEffortOrZero(date || ' ' || time) AS time,
            ip,
            toUInt64(toFloat64OrZero(cik)) AS cik,
            accession, extention,
            toUInt16(toFloat64OrZero(code)) AS code,
            toUInt64(toFloat64OrZero(size)) AS size,
            toFloat64OrZero(idx) = 1 AS idx,
            toFloat64OrZero(norefer) = 1 AS norefer,
            toFloat64OrZero(noagent) = 1 AS noagent,
            toUInt8(toFloat64OrZero(find)) AS find,
            toFloat64OrZero(crawler) = 1 AS crawler,
            browser
        FROM file('$f :: *.csv', CSVWithNames,
            'ip String, date String, time String, zone String, cik String, accession String,
             extention String, code String, size String, idx String, norefer String,
             noagent String, find String, crawler String, browser String')
        WHERE time != 0" --input_format_csv_empty_as_default 1 --input_format_skip_unknown_fields 1
    rm -f "$f"
}

# edgar_load_range <table> <from> <to inclusive>
edgar_load_range() {
    local t="$1" d="$2" to="$3" rc missing=0 loaded=0 skipped=0
    while [ "$d" \< "$to" ] || [ "$d" = "$to" ]; do
        rc=0; edgar_load_day "$t" "$d" || rc=$?
        case $rc in
            2) missing=$((missing + 1)) ;;
            3) skipped=$((skipped + 1)) ;;
            *) loaded=$((loaded + 1)) ;;
        esac
        log "$d: $loaded days loaded, $skipped already present, $missing not published"
        d="$(date_add "$d" '1 DAY')"
    done
    log "$loaded days loaded, $skipped already present, $missing not published"
}
