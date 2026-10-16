# The FCC's amateur radio licence database, from the weekly complete dump of the Universal
# Licensing System: https://data.fcc.gov/download/pub/uls/complete/l_amat.zip
#
# 197 MB of zip, 729 MB of pipe-delimited .dat, 10,562,722 records across eight files, regenerated
# every Sunday. The FCC serves only the current week and keeps no archive of past ones, so each
# snapshot replaces the last.
#
# WHAT IS DELIBERATELY NOT LOADED
#
# EN.dat carries, for all 1.7 million licensees, the full name and home street address; AM.dat
# carries the name of a club licence's trustee; HD.dat carries the name of the person who certified
# the application. All of it is public record by statute and it is what every callsign lookup site
# is built on. None of it is loaded here. See fcc_amateur_licenses.sql for the reasoning and
# fcc_amateur/monitor/run.sh, which asserts that none of those columns has reappeared.
#
# For the same reason the downloaded zip is NOT mirrored to the raw/ prefix in the bucket. That
# prefix is served publicly and anonymously from data.clickhouse.com, so mirroring the file would
# republish, unredacted, exactly what the table takes care not to - and it would build an archive
# of weekly snapshots of it, which the FCC itself does not keep.
#
# THE FILE FORMAT
#
# Pipe-delimited, no header, no quoting, one record type per file, and CRLF line endings - so the
# last field of every record carries a trailing carriage return. Field counts are fixed and uniform
# (HD 59, AM 18, EN 30, HS 6, checked over all 10.5 million records), which also means no value
# contains a pipe. The layouts below were derived from the data rather than from the FCC's
# documentation, which describes a shorter HD record than the one it now publishes.

FCC_URL="${FCC_URL:-https://data.fcc.gov/download/pub/uls/complete/l_amat.zip}"

# fcc_dat <file> <expected field count> - a sub-select over one .dat, with the CRLF stripped and
# the field count asserted. splitByChar on a line that is one field short would silently shift
# every column after the gap; requiring the exact count means a changed layout fails loudly.
fcc_dat() {
    printf "SELECT splitByChar('|', replaceAll(line, '\\\\r', '')) AS f FROM file('%s', LineAsString) WHERE length(f) = %s" "$1" "$2"
}

# fcc_date <expression> - "MM/DD/YYYY" to a Date, or NULL.
#
# Strict shape, then a round-trip. parseDateTimeBestEffort would read these, but it returns a
# DateTime32 and DateTime32 saturates: a typo'd year arrives as 2106-02-07, a plausible-looking
# date in the future that every query would believe. The round-trip also rejects a date that parses
# but is not real - 02/30/2015 - rather than silently returning some other day.
fcc_date() {
    local e="$1"
    printf "if(formatDateTime(toDateOrNull(substring(%s, 7, 4) || '-' || substring(%s, 1, 2) || '-' || substring(%s, 4, 2)), '%%m/%%d/%%Y') = %s, toDateOrNull(substring(%s, 7, 4) || '-' || substring(%s, 1, 2) || '-' || substring(%s, 4, 2)), NULL)" \
        "$e" "$e" "$e" "$e" "$e" "$e" "$e"
}

# fcc_licenses_select <dir> <snapshot date>
# HD is the licence, AM the amateur-specific part, EN the entity. All three are keyed on the FCC's
# unique system identifier; HD is the base because it is the one file that has a row for every
# licence (AM is missing 2,262 of them).
fcc_licenses_select() {
    local d="$1" snap="$2"
    cat <<SQL
SELECT
    hd.f[5] AS callsign,
    toUInt64OrZero(hd.f[2]) AS usi,
    hd.f[6] AS status,
    hd.f[7] AS radio_service,
    am.f[6] AS operator_class,
    am.f[7] AS group_code,
    toUInt8OrZero(am.f[8]) AS region_code,
    en.f[6] AS entity_type,
    $(fcc_date 'hd.f[8]') AS grant_date,
    $(fcc_date 'hd.f[9]') AS expired_date,
    $(fcc_date 'hd.f[10]') AS cancellation_date,
    $(fcc_date 'hd.f[43]') AS effective_date,
    $(fcc_date 'hd.f[44]') AS last_action_date,
    en.f[17] AS city,
    en.f[18] AS state,
    -- The ZIP, truncated to three digits. The source holds both the 5-digit and the 9-digit form
    -- and the first three are the same in each; anything shorter than three characters, which is
    -- what a foreign address leaves here, becomes '' rather than a partial code.
    if(length(en.f[19]) >= 3, substring(en.f[19], 1, 3), '') AS zip3,
    en.f[23] AS frn,
    am.f[9] AS trustee_callsign,
    am.f[16] AS previous_callsign,
    am.f[17] AS previous_operator_class,
    toDate('$snap') AS snapshot_date
FROM ($(fcc_dat "$d/HD.dat" 59)) AS hd
LEFT JOIN (SELECT f, toUInt64OrZero(f[2]) AS usi FROM ($(fcc_dat "$d/AM.dat" 18))) AS am
    ON toUInt64OrZero(hd.f[2]) = am.usi
LEFT JOIN (SELECT f, toUInt64OrZero(f[2]) AS usi FROM ($(fcc_dat "$d/EN.dat" 30))) AS en
    ON toUInt64OrZero(hd.f[2]) = en.usi
SQL
}

# fcc_history_select <dir> <snapshot date>
fcc_history_select() {
    local d="$1" snap="$2"
    cat <<SQL
SELECT
    toUInt64OrZero(f[2]) AS usi,
    f[4] AS callsign,
    $(fcc_date 'f[5]') AS log_date,
    f[6] AS code,
    toDate('$snap') AS snapshot_date
FROM ($(fcc_dat "$d/HS.dat" 6))
SQL
}

# fcc_load - download the current weekly file and replace both tables with it.
fcc_load() {
    local dir="$WORK_DIR/uls" zip="$WORK_DIR/l_amat.zip" bytes snap lic hist

    rm -rf "$dir"; mkdir -p "$dir"
    log "downloading $FCC_URL"
    # Not fetch_raw: see the note at the top of this file about what must not be mirrored.
    FETCH_FORCE=1 fetch "$FCC_URL" "$zip"
    bytes="$(stat -c %s "$zip")"
    unzip -o -q "$zip" -d "$dir" || die "the weekly file did not unzip"

    # The FCC's own creation date, from the `counts` member: "File Creation Date: Sun Oct 11
    # 09:18:07 EDT 2026". More honest than when we happened to download it, and it is what makes a
    # re-run on the same week a no-op rather than a second snapshot.
    snap="$(date -u -d "$(sed -n 's/^File Creation Date: *//p' "$dir/counts" | head -1)" +%F 2>/dev/null || true)"
    [ -n "$snap" ] || die "could not read the file creation date from $dir/counts"
    log "snapshot $snap, $(numfmt --to=iec "$bytes")"

    if [ "$(ch_query "SELECT count() FROM \`$DB\`.fcc_amateur_files FINAL WHERE snapshot_date = toDate('$snap')")" != 0 ] \
       && [ "${FCC_FORCE:-0}" != 1 ]; then
        log "$snap is already loaded"; rm -rf "$dir" "$zip"; return 0
    fi

    local s qid
    s="$(create_staging fcc_amateur_licenses)"
    qid="fcc-lic-$(date -u +%s)"
    INSERT_QUERY_ID="$qid" ch_insert_local "$s" "$(fcc_licenses_select "$dir" "$snap")" \
        --max_memory_usage 20000000000 || { ch_query "DROP TABLE IF EXISTS \`$DB\`.\`$s\`"; die "the licence insert failed"; }
    lic="$(inserted_rows "$qid")"
    [ "${lic:-0}" -gt 1000000 ] || { ch_query "DROP TABLE IF EXISTS \`$DB\`.\`$s\`"; die "only ${lic:-0} licences parsed; not replacing the table"; }
    replace_from_staging fcc_amateur_licenses "$s"

    s="$(create_staging fcc_amateur_history)"
    qid="fcc-hist-$(date -u +%s)"
    INSERT_QUERY_ID="$qid" ch_insert_local "$s" "$(fcc_history_select "$dir" "$snap")" \
        --max_memory_usage 20000000000 || { ch_query "DROP TABLE IF EXISTS \`$DB\`.\`$s\`"; die "the history insert failed"; }
    hist="$(inserted_rows "$qid")"
    [ "${hist:-0}" -gt 3000000 ] || { ch_query "DROP TABLE IF EXISTS \`$DB\`.\`$s\`"; die "only ${hist:-0} history rows parsed; not replacing the table"; }
    replace_from_staging fcc_amateur_history "$s"

    ch_query "INSERT INTO \`$DB\`.fcc_amateur_files (snapshot_date, bytes, licenses_loaded, history_loaded)
              VALUES (toDate('$snap'), $bytes, $lic, $hist)" >/dev/null
    rm -rf "$dir" "$zip"
    log "$snap: $(printf "%'d" "$lic") licences, $(printf "%'d" "$hist") history rows"
}
