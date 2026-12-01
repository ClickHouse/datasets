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
# missing for a scattering of days across the archive, and for weekends in some years), 3 when the
# day is already in.
#
# The load resumes by asking `edgar_logs_days`, not a cursor file, and not the data table either: a
# day whose INSERT was interrupted has rows in `edgar_logs` and would look finished. Its row lands
# in the ledger only once the INSERT returns, and whatever a previous attempt at this day did get
# in is removed first - by the parts that attempt created, which is why the INSERT is named after
# the day rather than left anonymous.
edgar_load_day() {
    local t="$1" d="$2" url f rows
    if [ "$(ch_query "SELECT count() > 0 FROM \`$DB\`.edgar_logs_days FINAL WHERE day = toDate('$d')")" = 1 ]; then
        return 3
    fi
    # Only when something is actually there: drop_parts_of flushes the logs, and doing that five
    # thousand times over a full load to discover nothing needs removing is not free.
    if [ "$(ch_query "SELECT count() > 0 FROM \`$DB\`.\`$t\` WHERE time >= toDate('$d') AND time < toDate('$d') + 1")" = 1 ]; then
        log "$d: an earlier attempt left rows behind; removing them"
        drop_parts_of "$t" "edgar-$d"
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
    INSERT_QUERY_ID="edgar-$d" ch_insert_local "$t" "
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
    rows="$(ch_query "SELECT count() FROM \`$DB\`.\`$t\` WHERE time >= toDate('$d') AND time < toDate('$d') + 1")"
    ch_query "INSERT INTO \`$DB\`.edgar_logs_days VALUES (toDate('$d'), $rows, now())" >/dev/null
    local _rc=$?
    # Keep the status of the work above: cleanup must not become this function's answer.
    # The caller writes the ledger row saying this unit is loaded when this returns 0, so a `rm`
    # that succeeds after a failed insert records a unit that is not there and nothing ever
    # retries it. adsb lost three days to exactly this on 2026-11-30; see adsblol_load_day.
    rm -f "$f"
    return "$_rc"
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


# edgar_load_filers <table> - the CIK-to-name lookup.
#
# One flat file, 39 MB, rewritten by the SEC rather than appended to, so the table is replaced
# whole. cik_lookup.py does the parsing; see its docstring for what the format does.
edgar_load_filers() {
    local t="$1" f stage n
    f="$WORK_DIR/cik-lookup-data.txt"
    curl -fsS --max-time 900 --retry 5 --retry-delay 10 --retry-all-errors \
         -A "$EDGAR_UA" -o "$f" "https://www.sec.gov/Archives/edgar/cik-lookup-data.txt" \
        || die "could not fetch the CIK lookup"
    [ -s "$f" ] || die "the CIK lookup is empty"
    stage="$(create_staging "$t")"
    if ! python3 "$DATASET_DIR/cik_lookup.py" < "$f" \
         | ch --max_insert_block_size=200000 --query "INSERT INTO \`$DB\`.\`$stage\` FORMAT TSV"; then
        ch_query "DROP TABLE IF EXISTS \`$DB\`.\`$stage\`"; rm -f "$f"; die "the CIK lookup failed to load"
    fi
    rm -f "$f"
    n="$(ch_query "SELECT count() FROM \`$DB\`.\`$stage\`")"
    # The file has held about a million lines for years; a tenth of that is a truncated download.
    if [ "${n:-0}" -le 500000 ]; then
        ch_query "DROP TABLE IF EXISTS \`$DB\`.\`$stage\`"; die "the CIK lookup parsed only $n rows"
    fi
    replace_from_staging "$t" "$stage"
    log "$t: $n names for $(ch_query "SELECT uniqExact(cik) FROM \`$DB\`.\`$t\`") CIKs"
}
