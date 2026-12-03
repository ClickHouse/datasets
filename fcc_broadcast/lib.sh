# US broadcast stations - TV, FM and AM - from the FCC, in two parts that come from two systems.
#
# 1. CDBS, the Media Bureau's Consolidated Database System, as a frozen snapshot.
#
#    https://transition.fcc.gov/Bureaus/MB/Databases/cdbs/all-cdbs-files.zip - 177 MB, 55
#    pipe-delimited .dat files, 1.19 GB unpacked. CDBS was where every broadcast application,
#    license and engineering record lived from the late 1990s; on 1 October 2023 the FCC moved
#    broadcast filings to LMS, its Licensing and Management System, and the CDBS files stopped
#    being updated. The last dump is stamped 10 January 2024 and is what is loaded here. It is the
#    deep history: 1.1 million applications, every FM, TV and AM engineering record, call sign
#    histories, AM tower arrays, antenna patterns.
#
#    LMS publishes its own daily dump (enterpriseefiling.fcc.gov, Current_LMS_Dump.zip), which
#    would carry the engineering record forward from 2023. That host, and www.fcc.gov, answer this
#    machine with an Akamai "Access Denied" (403) to every URL tried - https and http, with and
#    without browser headers - on 2026-11-28. So the engineering detail here stops in January
#    2024, and the README says so. If that changes, LMS is the natural next table set.
#
# 2. The live station directory, from the FCC's public inspection file system.
#
#    https://publicfiles.fcc.gov/api/service/{tv,fm,am}/facility/getall, then one request per
#    facility. About 19,000 stations, each with its current license status, channel, community,
#    licensee and, for television, network and Nielsen market. Refreshed weekly by replacing the
#    table; harvest.py does the fetching.
#
# What is deliberately not loaded
#
#    CDBS's party.dat and app_party.dat are the people and organisations behind applications -
#    names, street addresses, phone numbers and e-mail addresses of licensees, their lawyers and
#    engineers, and of whoever signed each form. ownership_structure.dat, positional_int.dat and
#    the other ownership-interest tables name every individual officer, director and shareholder
#    of every licensee, with their address, and in ownership_structure their gender, ethnicity and
#    race. None of those tables is loaded, and two columns are dropped from tables that are:
#    the station's mailing street address and ZIP in facility.dat, and the licensee's name in
#    ownership_report.dat (often a person's). The live directory's contacts - names, e-mail
#    addresses and phone numbers of station staff - are never even written to disk; see
#    harvest.py. The licensee's name in the live directory is kept only when it is plainly an
#    organisation's: the rule is below and the monitor checks it.
#
#    For the same reason the CDBS zip is not mirrored to the bucket's raw/ prefix. It contains
#    every one of those tables, and raw/ is public and anonymous.

FCC_CDBS_URL="${FCC_CDBS_URL:-https://transition.fcc.gov/Bureaus/MB/Databases/cdbs/all-cdbs-files.zip}"
FCC_PF_URL="${FCC_PF_URL:-https://publicfiles.fcc.gov/api/service}"
export FCC_PF_URL

# The licensee's name is kept when it names an organisation and withheld when it may name a
# person. A broadcast license can be held by an individual - about a quarter of the licensees in
# CDBS's party table are - and "Shirley W. Evans" is a person's name however public the license
# is. Organisations announce themselves: a legal form (LLC, Inc., Corporation), a public body
# (University, County, Board), a church, or the trade itself (Broadcasting, Media, Radio). So a
# name is kept if it carries one of those words and none of the words that mark a person acting
# in some capacity - "d/b/a" (an individual trading under a name), "Estate of", "Receiver",
# "Trustee", "Debtor in possession" - and withheld otherwise. Measured against the 49,945
# licensee parties in CDBS: 38,081 kept, 11,864 withheld. The error runs the safe way: some
# organisations are withheld ("CSN International", "WNET"), and what is withheld is the name
# alone - the station, its license and its licensee's city and state are all still there.
# RE2 syntax, matched case-insensitively.
FCC_ORG_RE='(?i)\b(LLC|L\.L\.C|INC|INCORPORATED|CORP|CORPORATION|COMPANY|CO|LTD|LP|L\.P|LLP|PLLC|FOUNDATION|ASSOCIATION|ASSN|SOCIETY|UNIVERSITY|COLLEGE|SCHOOLS?|ACADEMY|INSTITUTE|BOARD|DISTRICT|COUNTY|CITY|TOWN|VILLAGE|STATE|COMMONWEALTH|AUTHORITY|COMMISSION|DEPARTMENT|TRIBE|TRIBAL|NATION|CHURCH|MINISTRY|MINISTRIES|FELLOWSHIP|TEMPLE|PARISH|DIOCESE|MISSION|CHAPEL|ASSEMBLY|CONGREGATION|BROADCASTING|BROADCASTERS|BROADCAST|COMMUNICATIONS|MEDIA|RADIO|TELEVISION|TV|NETWORKS?|ENTERPRISES|GROUP|HOLDINGS|PARTNERS|PARTNERSHIP|VENTURES|COOPERATIVE|COUNCIL|CENTER|CENTRE|CLUB|LEAGUE|ALLIANCE|PROJECT|SERVICES|SYSTEMS|PUBLIC|EDUCATIONAL|COMMUNITY|PBS|NPR)\b'
FCC_PERSON_RE='(?i)(\bD/?B/?A\b|\bT/?A\b|\bESTATE OF\b|\bEXECUT(OR|RIX)\b|\bRECEIVER\b|\bTRUSTEES?\b|\bDEBTOR\b|\bMRS?\.|\bMS\.|\bDR\.)'

# fcc_licensee_expr <name expression> - the name if the rule keeps it, else ''. The backslashes
# are doubled because a ClickHouse string literal reads '\b' as a backspace, which would make
# every \b in the patterns match nothing at all.
fcc_licensee_expr() {
    printf "if(match(%s, '%s') AND NOT match(%s, '%s'), trimBoth(%s), '')" \
        "$1" "${FCC_ORG_RE//\\/\\\\}" "$1" "${FCC_PERSON_RE//\\/\\\\}" "$1"
}

################################################################################
# CDBS
################################################################################

# The layouts. CDBS's own readme (_readme.html, "Update: 4/1/2008" as currently served) is out of
# date: it documents 27 fields of facility.dat where the file has 30, 15 of application.dat where
# it has 26, and nothing at all for sixteen of the files. A later revision of the same readme,
# "Update: 11/7/2014", is on the Wayback Machine (captured 2017-12-08) and the FCC has since
# replaced it with the older one; its layouts match the field count of every one of the 55 files
# exactly. cdbs_layouts.tsv is that revision's layouts for the tables loaded here, one line per
# field: table, position, column name, documented type.
#
# The loader takes each target column's position from that file by name, so the .sql files can
# drop or reorder columns without anything shifting, and before inserting a table it checks that
# every typed column parses - see cdbs_check.
CDBS_LAYOUTS="$DATASET_DIR/cdbs_layouts.tsv"

cdbs_all_tables() { cut -f1 "$CDBS_LAYOUTS" | uniq; }
cdbs_nfields() { awk -F'\t' -v t="$1" '$1 == t { n = $2 } END { print n + 0 }' "$CDBS_LAYOUTS"; }
cdbs_pos() { awk -F'\t' -v t="$1" -v c="$2" '$1 == t && $3 == c { print $2 }' "$CDBS_LAYOUTS"; }

# cdbs_source <file> <field count>
#
# The format: pipe-delimited, no header, no quoting, CRLF line endings, and every record ends in
# "|^|" - the fields, joined by "|", then a "^" end-of-record field and a final "|". A record is
# accepted only if it ends that way and has exactly the documented number of fields; a record one
# field short would otherwise shift every column after the gap. Every file loaded here has 0
# records that fail this, and cdbs_check refuses a file with any.
cdbs_source() {
    printf "SELECT splitByChar('|', substring(l, 1, length(l) - 3)) AS f, endsWith(l, '|^|') AND length(f) = %s AS ok FROM (SELECT replaceRegexpOne(line, '\\\\r\$', '') AS l FROM file('%s', LineAsString))" "$2" "$1"
}

# cdbs_date <expression> - "MM/DD/YYYY" to a Date32, or NULL.
#
# Date32, not Date: CDBS has license and call sign dates back to 1900, which a Date would clamp to
# 1970. Strict shape, then a round trip, as fcc_amateur does it: a date that is not real, or one
# outside Date32's 1900-2299 (the data has a few: a call sign effective in 3017, a cut-off date in
# 9696), comes back as NULL rather than as some other day.
cdbs_date() {
    local e="$1" d
    d="toDate32OrNull(substring($e, 7, 4) || '-' || substring($e, 1, 2) || '-' || substring($e, 4, 2))"
    printf "if(match(%s, '^[0-9]{2}/[0-9]{2}/[0-9]{4}\$') AND formatDateTime(%s, '%%m/%%d/%%Y') = %s, %s, NULL)" "$e" "$d" "$e" "$d"
}

# cdbs_columns <table> - "name<TAB>type<TAB>position in the source" for every stored column of the
# target table, from the live schema. Dies if a column is not in the documented layout: a name
# typed wrongly in a .sql file must not load as an empty column.
cdbs_columns() {
    local t="$1" name type pos
    ch_query "SELECT name, type FROM system.columns
              WHERE database = '$DB' AND table = 'fcc_broadcast_cdbs_$t'
                AND default_kind NOT IN ('ALIAS', 'MATERIALIZED') AND name != 'snapshot_date'
              ORDER BY position" |
    while IFS=$'\t' read -r name type; do
        pos="$(cdbs_pos "$t" "$name")"
        [ -n "$pos" ] || die "fcc_broadcast_cdbs_$t.$name is not in the documented layout of $t.dat"
        printf '%s\t%s\t%s\n' "$name" "$type" "$pos"
    done
}

# cdbs_convert <type> <raw expression> - the typed value of one field.
cdbs_convert() {
    case "$1" in
        Int32)               printf "toInt32OrZero(trimBoth(%s))" "$2" ;;
        'Nullable(Int32)')   printf "toInt32OrNull(trimBoth(%s))" "$2" ;;
        'Nullable(Float64)') printf "toFloat64OrNull(trimBoth(%s))" "$2" ;;
        'Nullable(Date32)')  cdbs_date "$2" ;;
        String|'LowCardinality(String)') printf "trimBoth(%s)" "$2" ;;
        *) die "no conversion for type $1" ;;
    esac
}

# cdbs_select <table> <file> <snapshot date> - the projection that loads one table.
cdbs_select() {
    local t="$1" file="$2" snap="$3" n spec cols=() name type pos
    n="$(cdbs_nfields "$t")"
    # Into a variable first: a die inside a process substitution would end only the subshell.
    spec="$(cdbs_columns "$t")" || exit 1
    while IFS=$'\t' read -r name type pos; do
        cols+=("$(cdbs_convert "$type" "f[$pos]") AS \`$name\`")
    done <<<"$spec"
    [ "${#cols[@]}" -gt 0 ] || die "no columns for $t"
    printf 'SELECT %s, toDate(%s) AS snapshot_date FROM (%s) WHERE ok' \
        "$(IFS=,; echo "${cols[*]}")" "'$snap'" "$(cdbs_source "$file" "$n")"
}

# cdbs_check <table> <file> - refuses a file whose layout is not the documented one.
#
# Field count and end marker on every record, and then, for every typed column, that a value
# which is there converts. A layout that has shifted by one field puts call signs in an int
# column and dates in a float column, and this is where that shows. Dates outside Date32's range
# are not counted: they are typos in the source, and they load as NULL.
cdbs_check() {
    local t="$1" file="$2" n spec checks=() name type pos r bad
    n="$(cdbs_nfields "$t")"
    spec="$(cdbs_columns "$t")" || exit 1
    while IFS=$'\t' read -r name type pos; do
        r="f[$pos]"
        case "$type" in
            Int32|'Nullable(Int32)')
                checks+=("tuple('$name', countIf($r != '' AND toInt32OrNull(trimBoth($r)) IS NULL))") ;;
            'Nullable(Float64)')
                checks+=("tuple('$name', countIf($r != '' AND toFloat64OrNull(trimBoth($r)) IS NULL))") ;;
            'Nullable(Date32)')
                checks+=("tuple('$name', countIf($r != '' AND ($(cdbs_date "$r")) IS NULL AND toUInt16OrZero(substring($r, 7, 4)) BETWEEN 1900 AND 2299))") ;;
        esac
    done <<<"$spec"
    # One query over the file: the malformed records, then every typed column with a failure.
    bad="$(ch_local --query "
        SELECT arrayStringConcat(arrayMap(p -> p.1 || ': ' || toString(p.2),
                   arrayFilter(p -> p.2 > 0, [tuple('malformed records', countIf(NOT ok))$(printf ', %s' "${checks[@]}")])), '; ')
        FROM ($(cdbs_source "$file" "$n"))" 2>&1)" || die "$t: could not check $file: $bad"
    [ -z "$bad" ] || die "$t: $file is not in the documented layout ($bad); not loading it"
}

# cdbs_load - download the frozen CDBS bundle and load every table in cdbs_layouts.tsv.
#
# Each table is replaced whole from a staging table and recorded in fcc_broadcast_cdbs_files
# afterwards, so a run interrupted between the two simply replaces that table again next time; a
# table already in the ledger for this snapshot is skipped. CDBS is frozen, so in practice this
# runs once.
#
#   CDBS_TABLES="facility application"   only these tables (smoke tests)
#   FCC_CDBS_ZIP=<path>                  use a copy of the bundle already on disk
#   FCC_FORCE=1                          reload tables already in the ledger
cdbs_load() {
    local zip="${FCC_CDBS_ZIP:-$WORK_DIR/all-cdbs-files.zip}" dir="$WORK_DIR/cdbs" tables t f snap
    local s qid sql rows records bytes
    tables="${CDBS_TABLES:-$(cdbs_all_tables | tr '\n' ' ')}"
    [ -n "${tables// /}" ] || die "no CDBS tables to load"

    if [ -z "${FCC_CDBS_ZIP:-}" ]; then
        log "downloading $FCC_CDBS_URL"
        # Not fetch_raw: the bundle carries the party and ownership tables that are deliberately
        # not loaded, and raw/ is public. See the note at the top of this file.
        fetch "$FCC_CDBS_URL" "$zip" || die "could not download $FCC_CDBS_URL"
    fi
    [ -s "$zip" ] || die "$zip is missing or empty"
    rm -rf "$dir"; mkdir -p "$dir"
    # Only the members that are loaded: the rest (party.dat and the ownership-interest tables
    # among them) never touch the disk unpacked.
    # shellcheck disable=SC2086
    unzip -o -q "$zip" $(printf '%s.dat ' $tables) -d "$dir" || die "could not unpack the CDBS bundle"

    # The snapshot is the date the FCC wrote the files, from the zip's member timestamps: the last
    # bundle's are all 2024-01-10, the day its index page says it was generated.
    snap="$(for f in "$dir"/*.dat; do date -u -r "$f" +%F; done | sort | tail -1)"
    [ -n "$snap" ] || die "could not date the CDBS bundle"
    log "CDBS bundle of $snap: $tables"

    for t in $tables; do
        f="$dir/$t.dat"
        [ -s "$f" ] || die "$t.dat is not in the bundle"
        if [ "${FCC_FORCE:-0}" != 1 ] && [ "$(ch_query "SELECT count() FROM \`$DB\`.fcc_broadcast_cdbs_files FINAL
                                                       WHERE table_name = '$t' AND snapshot_date = toDate('$snap')")" != 0 ]; then
            log "$t: already loaded from the $snap bundle"; continue
        fi
        cdbs_check "$t" "$f"
        sql="$(cdbs_select "$t" "$f" "$snap")" || die "$t: could not build the projection"
        records="$(wc -l < "$f")"
        bytes="$(stat -c %s "$f")"
        s="$(create_staging "fcc_broadcast_cdbs_$t")"
        qid="fcc-broadcast-cdbs-$t-$(date -u +%s)"
        INSERT_QUERY_ID="$qid" ch_insert_local "$s" "$sql" --max_memory_usage 20000000000 \
            || { ch_query "DROP TABLE IF EXISTS \`$DB\`.\`$s\`"; die "$t: the insert failed"; }
        rows="$(inserted_rows "$qid")"
        # Every record passed cdbs_check, so every record must have arrived.
        [ "$rows" = "$records" ] || { ch_query "DROP TABLE IF EXISTS \`$DB\`.\`$s\`"; die "$t: $records records in the file, $rows inserted; not replacing the table"; }
        replace_from_staging "fcc_broadcast_cdbs_$t" "$s"
        ch_query "INSERT INTO \`$DB\`.fcc_broadcast_cdbs_files (table_name, snapshot_date, file_bytes, records, rows_loaded)
                  VALUES ('$t', toDate('$snap'), $bytes, $records, $rows)" >/dev/null
        log "$t: $(printf "%'d" "$rows") rows"
    done
    rm -rf "$dir"
    [ -n "${FCC_CDBS_ZIP:-}" ] || rm -f "$zip"
}

################################################################################
# The live station directory
################################################################################

# pf_select <jsonl file> <snapshot date> - harvest.py's output, typed, with the licensee rule.
pf_select() {
    local file="$1" snap="$2" lic
    lic="$(fcc_licensee_expr partyName)"
    cat <<SQL
SELECT
    toUInt32(id) AS facility_id,
    list_service AS service,
    trimBoth(callSign) AS callsign,
    serviceName AS service_name,
    facilityType AS facility_type,
    status,
    $(cdbs_date statusDate) AS status_date,
    $(cdbs_date licenseExpirationDate) AS license_expiration_date,
    toFloat64OrNull(frequency) AS frequency,
    toUInt16OrNull(rfChannel) AS rf_channel,
    virtualChannel AS virtual_channel,
    band,
    communityCity AS community_city,
    communityState AS community_state,
    $lic AS licensee,
    toUInt8(trimBoth(partyName) != '' AND $lic = '') AS licensee_withheld,
    partyCity AS licensee_city,
    partyState AS licensee_state,
    nielsenDma AS nielsen_dma,
    networkAfil AS network_affiliation,
    toUInt8(activeInd = 'Y') AS active,
    authAppIdLMS AS lms_authorization_id,
    lmsRenewalId AS lms_renewal_id,
    toDate('$snap') AS snapshot_date
FROM file('$file', JSONEachRow,
    'id String, callSign String, serviceName String, serviceCode String, facilityType String,
     status String, statusDate String, licenseExpirationDate String, frequency String,
     rfChannel String, virtualChannel String, band String, communityCity String,
     communityState String, partyName String, partyCity String, partyState String,
     nielsenDma String, networkAfil String, authAppIdLMS String, lmsRenewalId String,
     list_service String, activeInd String')
-- The getall lists carry three test fixtures, TV123, FM123 and AM123, with ids -12, -10 and -11
-- (seen 2026-11-29). They are not stations, and their negative ids made toUInt32 fail the whole
-- insert after a two-hour harvest. Only the negative ids are dropped; any other id that is not a
-- number still fails the load, which is what it should do.
WHERE NOT startsWith(id, '-')
SQL
}

# pf_load - harvest the directory and replace fcc_broadcast_facilities with it.
#
#   FCC_PF_LIMIT=<n>   only the first n facilities of each list (smoke tests)
#   FCC_FORCE=1        harvest again although today's snapshot is in the ledger
#   FCC_REUSE_HARVEST=1  load today's harvest file again instead of fetching (after a failed insert)
pf_load() {
    local out="$WORK_DIR/facilities.jsonl" summary="$WORK_DIR/facilities.json" snap s qid rows
    local fetched requested not_found failed ltv lfm lam fixtures
    snap="$(today_utc)"
    if [ "${FCC_FORCE:-0}" != 1 ] && [ "$(ch_query "SELECT count() FROM \`$DB\`.fcc_broadcast_facility_snapshots FINAL
                                                   WHERE snapshot_date = toDate('$snap')")" != 0 ]; then
        log "the directory of $snap is already loaded"; return 0
    fi
    if [ "${FCC_REUSE_HARVEST:-0}" = 1 ] && [ -s "$out" ] && [ -s "$summary" ] \
       && [ "$(date -u -r "$out" +%F)" = "$snap" ]; then
        # Two hours of requests are not worth repeating to retry an insert: a harvest written
        # today is today's snapshot. Only on request, and only a file from today.
        log "reusing today's harvest in $out"
    else
        rm -f "$out" "$summary"
        log "harvesting the public inspection file directory from $FCC_PF_URL"
        python3 -I "$DATASET_DIR/harvest.py" "$out" "$summary" || die "the harvest failed; the table is unchanged"
    fi
    [ -s "$out" ] || die "the harvest wrote nothing"

    # The summary, read by a parser rather than by a sed over JSON.
    read -r requested fetched not_found failed ltv lfm lam < <(python3 -I -c '
import json, sys
d = json.load(open(sys.argv[1]))
print(d["requested"], d["fetched"], d["not_found"], d["failed"], d["listed"]["tv"], d["listed"]["fm"], d["listed"]["am"])' "$summary")
    # A facility the list names and the record endpoint does not know is the FCC's own
    # inconsistency, and a handful is normal; many means the endpoint has changed.
    [ "$not_found" -le $((requested / 100)) ] || die "$not_found of $requested facilities were not found; not replacing the table"

    s="$(create_staging fcc_broadcast_facilities)"
    qid="fcc-broadcast-facilities-$snap-$(date -u +%s)"
    INSERT_QUERY_ID="$qid" ch_insert_local "$s" "$(pf_select "$out" "$snap")" \
        || { ch_query "DROP TABLE IF EXISTS \`$DB\`.\`$s\`"; die "the facilities insert failed"; }
    rows="$(inserted_rows "$qid")"
    # pf_select drops the FCC's test fixtures (negative ids), so they are counted out here and
    # nothing else is: every other record fetched must arrive.
    fixtures="$(ch_local --query "SELECT countIf(startsWith(id, '-')) FROM file('$out', JSONEachRow, 'id String')")"
    [ "$rows" = "$((fetched - fixtures))" ] || { ch_query "DROP TABLE IF EXISTS \`$DB\`.\`$s\`"; die "$fetched facilities fetched ($fixtures test fixtures), $rows inserted; not replacing the table"; }
    replace_from_staging fcc_broadcast_facilities "$s"
    ch_query "INSERT INTO \`$DB\`.fcc_broadcast_facility_snapshots
                  (snapshot_date, listed_tv, listed_fm, listed_am, requested, fetched, not_found, failed, rows_loaded)
              VALUES (toDate('$snap'), $ltv, $lfm, $lam, $requested, $fetched, $not_found, $failed, $rows)" >/dev/null
    rm -f "$out"
    log "$snap: $(printf "%'d" "$rows") facilities ($ltv TV, $lfm FM, $lam AM listed; $not_found not found, $failed failed)"
}
