# The RIPE NCC RPKI repository archive: https://ftp.ripe.net/rpki/
#
# RIPE NCC runs a validator against the global RPKI repository and archives what it saw, once a
# day, per trust anchor:
#
#   https://ftp.ripe.net/rpki/<tal>.tal/<YYYY>/<MM>/<DD>/roas.csv.xz
#
# roas.csv is the resolved set of Route Origin Authorisations - URI, ASN, prefix, max length and
# the validity window of the certificate underneath. The same directory also holds repo.tar.xz
# (the entire signed repository, from 2011) and, since 2023, output.json.xz and the validator log;
# this loader takes roas.csv, which is the part that is a table.
#
# roas.csv begins in March 2015. The five current TALs run to today; the five apnic-* ones are from
# the years when APNIC published a trust anchor per region, and localcert is a test anchor - all of
# them stopped between 2018 and 2019 and are kept because the archive kept them.

RPKI_BASE="${RPKI_BASE:-https://ftp.ripe.net/rpki}"
RPKI_TALS="${RPKI_TALS:-afrinic apnic arin lacnic ripencc apnic-afrinic apnic-arin apnic-iana apnic-lacnic apnic-ripe localcert}"
RPKI_JOBS="${RPKI_JOBS:-6}"
RPKI_CURL=(curl -sS --fail --retry 5 --retry-delay 3 --max-time 600 -L)

# rpki_months <tal> - every YYYYMM the archive has a directory for.
rpki_months() {
    local t="$1" y m
    # Separate statements, deliberately: with `set -u` bash expands every word of a `local`
    # before it performs any of its assignments, so `local a="$1" b="$a"` is an
    # unbound-variable error - or worse, silently picks up a global of the same name.
    local f="$STATE_DIR/months-$t.txt"
    if [ ! -s "$f" ] || [ "$(( $(date +%s) - $(stat -c %Y "$f") ))" -gt 86400 ]; then
        : > "$f.tmp"
        for y in $("${RPKI_CURL[@]}" "$RPKI_BASE/$t.tal/" 2>/dev/null | grep -oE 'href="[0-9]{4}/"' | grep -oE '[0-9]{4}'); do
            for m in $("${RPKI_CURL[@]}" "$RPKI_BASE/$t.tal/$y/" 2>/dev/null | grep -oE 'href="[0-9]{2}/"' | grep -oE '[0-9]{2}'); do
                printf '%s%s\n' "$y" "$m" >> "$f.tmp"
            done
        done
        sort -u "$f.tmp" > "$f"; rm -f "$f.tmp"
    fi
    cat "$f"
}

# rpki_days <tal> <YYYYMM> - the days of that month the archive has a directory for.
#
# Cached, and a month that is over is cached for good: the archive does not go back and add a day
# to 2017. Only the current month is re-listed, which keeps the daily update to one listing per
# TAL instead of the hundreds that rebuilding the whole index would cost.
rpki_days() {
    local t="$1" ym="$2" cur
    local f="$STATE_DIR/days/$t-$ym.txt"
    cur="$(date -u +%Y%m)"
    mkdir -p "$STATE_DIR/days"
    if [ ! -s "$f" ] || { [ "$ym" = "$cur" ] && [ "$(( $(date +%s) - $(stat -c %Y "$f") ))" -gt 3600 ]; }; then
        "${RPKI_CURL[@]}" "$RPKI_BASE/$t.tal/${ym:0:4}/${ym:4:2}/" 2>/dev/null \
            | grep -oE 'href="[0-9]{2}/"' | grep -oE '[0-9]{2}' | sort -u > "$f.tmp" || : > "$f.tmp"
        mv "$f.tmp" "$f"
    fi
    cat "$f"
}

# The parse. roas.csv is quoted CSV with a header:
#
#   URI,ASN,IP Prefix,Max Length,Not Before,Not After
#   "rsync://.../x.roa",AS196714,171.33.184.0/21,21,2015-01-01 01:12:03,2016-07-01 00:00:00
#
# The header is filtered out in SQL rather than with a WithNames format, because every day of
# every TAL is read in one statement and only the first line of each file is a header - a
# WithNames format would eat one real row from each of the other thirty.
#
# Every output column is aliased to its target name: ch_insert_local moves rows as FORMAT Native,
# which matches by *name*, and an unaliased expression matches nothing and inserts silently.
rpki_select() {
    cat <<'SQL'
WITH splitByChar('/', prefix) AS p
SELECT
    toIPv6(if(position(p[1], ':') > 0, p[1], '::ffff:' || p[1])) AS prefix_ip,
    toUInt8OrZero(p[2]) AS prefix_length,
    -- "AS13335", and in a handful of old rows a bare number. AS0 is a real ROA meaning
    -- "this prefix must not be originated by anyone", so 0 is a value, not a parse failure.
    toUInt32OrZero(replaceOne(asn_raw, 'AS', '')) AS asn,
    toDate(parseDateTimeBestEffortOrZero(extract(_file, '[0-9]{8}'))) AS snapshot_date,
    extract(_file, '^([a-z-]+)-') AS tal,
    -- An empty Max Length is not zero. RFC 6482 makes maxLength optional, and a ROA without one
    -- authorises the prefix at exactly its own length - so the right value is prefix_length, and
    -- 0 would make "does this ROA cover a /24 announcement" answer no for 3.4 million rows.
    -- RIPE's validator left the field empty until 2021-09-30 and has filled it in since.
    if(max_length = '', toUInt8OrZero(p[2]), toUInt8OrZero(max_length)) AS max_length,
    prefix,
    parseDateTimeBestEffortOrNull(not_before_raw) AS not_before,
    parseDateTimeBestEffortOrNull(not_after_raw) AS not_after,
    uri
FROM file('__GLOB__', CSV,
          'uri String, asn_raw String, prefix String, max_length String,
           not_before_raw String, not_after_raw String')
WHERE uri != 'URI' AND position(prefix, '/') > 0
SQL
}

# rpki_ledger_days <tal> <YYYYMM>
rpki_ledger_days() {
    ch_query "SELECT arrayStringConcat(arrayMap(d -> formatDateTime(d, '%Y%m%d'), days), ' ')
              FROM \`$DB\`.rpki_files FINAL
              WHERE tal = '$1' AND month = toDate('${2:0:4}-${2:4:2}-01')" 2>/dev/null || true
}

# rpki_load_unit <tal> <YYYYMM>
# Loads only the days the ledger does not already have. See rir_delegations for why this is a
# difference rather than a reload.
rpki_load_unit() {
    local t="$1" ym="$2" dir dd day have fetched=() n
    local month_start="${ym:0:4}-${ym:4:2}-01"
    have="$(rpki_ledger_days "$t" "$ym")"
    dir="$WORK_DIR/$t-$ym"; rm -rf "$dir"; mkdir -p "$dir"

    for dd in $(rpki_days "$t" "$ym"); do
        day="$ym$dd"
        [[ " $have " == *" $day "* ]] && continue
        # The file name carries the TAL and the date, because both are read back out of it in the
        # SELECT: one statement reads the whole month and has no other way to tell the days apart.
        if "${RPKI_CURL[@]}" "$RPKI_BASE/$t.tal/${ym:0:4}/${ym:4:2}/$dd/roas.csv.xz" -o "$dir/$t-$day.csv.xz" 2>/dev/null; then
            fetched+=("$day")
        else
            rm -f "$dir/$t-$day.csv.xz"
        fi
    done

    n=${#fetched[@]}
    [ "$n" -gt 0 ] || { rm -rf "$dir"; return 0; }

    local qid="rpki-$t-$ym-$(date -u +%s)"
    local sel out; sel="$(rpki_select | sed "s#__GLOB__#$dir/*.csv.xz#")"
    # A month with no ROAs in it is not a failure. The four apnic-<region> trust anchors ran from
    # 2015 to 2018 and RIPE's validator never saw a single ROA under any of them - every roas.csv
    # under apnic-afrinic, apnic-arin, apnic-lacnic and apnic-ripe is the header line and nothing
    # else. That is 108 TAL-months, and treating the empty insert as an error meant they were
    # re-listed, re-fetched and re-failed on every run forever: the backfill could not finish, and
    # it exited non-zero while every byte the archive has was in fact loaded. The days go into the
    # ledger with zero rows, which is why the monitor compares ledger days to table days with <=.
    if ! out="$(INSERT_QUERY_ID="$qid" ch_insert_local rpki_roas "$sel" 2>&1)" \
       && [[ "$out" != *NO_DATA_TO_INSERT* ]]; then
        warn "$t $ym: insert failed"; printf '%s\n' "$out" | head -3 >&2
        drop_parts_of rpki_roas "$qid"
        rm -rf "$dir"; return 1
    fi
    local rows; rows="$(inserted_rows "$qid")"

    local prev days_sql d
    prev="$(ch_query "SELECT rows_loaded FROM \`$DB\`.rpki_files FINAL
                      WHERE tal = '$t' AND month = toDate('$month_start')" 2>/dev/null)"
    days_sql=""
    for d in "${fetched[@]}" $have; do
        [ -n "$d" ] || continue
        days_sql="$days_sql${days_sql:+, }toDate('${d:0:4}-${d:4:2}-${d:6:2}')"
    done
    ch_query "INSERT INTO \`$DB\`.rpki_files (tal, month, days, rows_loaded)
              SELECT '$t', toDate('$month_start'), arraySort(arrayDistinct([$days_sql])), ${prev:-0} + $rows" >/dev/null
    rm -rf "$dir"
    log "$t $ym: $n new day(s), $(printf "%'d" "$rows") rows"
}
