# Companies House - the UK register of companies: the monthly company snapshot and the daily
# snapshot of people with significant control.
#
# https://download.companieshouse.gov.uk/en_output.html   Free Company Data Product (monthly)
# https://download.companieshouse.gov.uk/en_pscdata.html  PSC snapshot (daily)
#
# Licence: Crown copyright material is published under the Open Government Licence v3.0, and the
# register itself is made available by Companies House under s.47 of the Copyright, Designs and
# Patents Act 1988 with "no rules or requirements on how the information on the public register
# is used" (Companies House, Our public task, copyright and Crown copyright).
#
# Both products are whole snapshots - the live companies at the end of last month, every PSC
# record (current and ceased) at the end of yesterday - so each build replaces its tables
# through staging. Nothing is appended, nothing can double.
#
# Company data: one zip holding one CSV, ~5.7 M rows and 55 columns, with a header whose names
# carry stray leading spaces. Read by position as CSV with every column a String, after the
# header is checked against the expected names; dates are dd/mm/yyyy, and reach back to the
# 1850s (Date32).
#
# PSC: one zip holding one 15 GB JSON-lines file, ~16 M records. Each line is
# {"company_number": ..., "data": {...}} where data.kind says what it is: a person with
# significant control (individual, corporate entity, legal person, or a "super-secure" one whose
# details are suppressed), a registrable beneficial owner of an overseas entity (the same four
# kinds, from the Register of Overseas Entities), a statement that a company has no PSC or has
# not identified one, or a company's exemptions. The last line is a totals record with the
# counts Companies House itself puts on the file, which the build and the monitor check against.

CH_BASE="${CH_BASE:-https://download.companieshouse.gov.uk}"
CH_UA="${CH_UA:-ClickHouse public datasets (datasets@clickhouse.com)}"
CH_INSERT_ARGS_DEFAULT=(--min_insert_block_size_rows 1000000 --min_insert_block_size_bytes 536870912 --max_insert_threads 1)

# ch_insert_local reads CH_INSERT_ARGS, and it has to be set as an array statement: bash cannot pass
# an array as a per-command prefix (`CH_INSERT_ARGS=(...) cmd`), which arrives as the literal string
# "(--min_insert...)" and failed the first writer run on 2026-11-29 with a ClickHouse syntax error.
# Every insert in this dataset wants the same settings.
CH_INSERT_ARGS=("${CH_INSERT_ARGS_DEFAULT[@]}")

# ch_page <page> - a page of the download site. The site answers a "Service Unavailable" page
# with HTTP 200 while it is down (seen for most of 2026-11-28 on en_output.html), so the page is
# returned as it is and the caller decides from its links whether it is the real one.
ch_page() {
    curl -fsS -A "$CH_UA" --retry 5 --max-time 120 "$CH_BASE/$1"
}

# ch_link <page body> <regex> - the one link on the page matching the regex; dies otherwise,
# quoting what the page said, so an outage page never reads as "nothing new".
ch_link() {
    local body="$1" re="$2" links
    links="$(grep -oE "href=\"$re\"" <<<"$body" | sed -E 's/^href="(.*)"$/\1/' | sort -u)" || true
    if [ "$(grep -c . <<<"$links")" != 1 ]; then
        die "expected one link matching $re, found $(grep -c . <<<"$links"); the page says: $(sed 's/<[^>]*>/ /g' <<<"$body" | tr -s ' \n' ' ' | grep -oE 'Service Unavailable|Not Found|[A-Z][a-z]+ [a-z]+ temporarily unavailable' | head -1)"
    fi
    printf '%s' "$links"
}

# ch_fetch <file> <dest> - downloads one file of the site, refusing anything that is not a zip.
ch_fetch() {
    local name="$1" dest="$2" code
    if [ -s "$dest" ] && unzip -tq "$dest" >/dev/null 2>&1; then return 0; fi
    mkdir -p "$(dirname "$dest")"
    rm -f "$dest.part"
    log "fetching $name"
    code="$(curl -sS -A "$CH_UA" --retry 5 --retry-delay 10 --max-time 7200 \
                 -o "$dest.part" -w '%{http_code}' "$CH_BASE/$name")" || code="${code:-000}"
    [ "$code" = 200 ] || { rm -f "$dest.part"; die "$CH_BASE/$name answered HTTP $code"; }
    unzip -tq "$dest.part" >/dev/null 2>&1 || { rm -f "$dest.part"; die "$name is not a valid zip"; }
    mv -f "$dest.part" "$dest"
}

################################################################################
# Company data
################################################################################

# The header, verbatim (Companies House's own spacing). Read by position; checked by name.
CH_COMPANY_HEADER='CompanyName, CompanyNumber,RegAddress.CareOf,RegAddress.POBox,RegAddress.AddressLine1, RegAddress.AddressLine2,RegAddress.PostTown,RegAddress.County,RegAddress.Country,RegAddress.PostCode,CompanyCategory,CompanyStatus,CountryOfOrigin,DissolutionDate,IncorporationDate,Accounts.AccountRefDay,Accounts.AccountRefMonth,Accounts.NextDueDate,Accounts.LastMadeUpDate,Accounts.AccountCategory,Returns.NextDueDate,Returns.LastMadeUpDate,Mortgages.NumMortCharges,Mortgages.NumMortOutstanding,Mortgages.NumMortPartSatisfied,Mortgages.NumMortSatisfied,SICCode.SicText_1,SICCode.SicText_2,SICCode.SicText_3,SICCode.SicText_4,LimitedPartnerships.NumGenPartners,LimitedPartnerships.NumLimPartners,URI,PreviousName_1.CONDATE, PreviousName_1.CompanyName, PreviousName_2.CONDATE, PreviousName_2.CompanyName,PreviousName_3.CONDATE, PreviousName_3.CompanyName,PreviousName_4.CONDATE, PreviousName_4.CompanyName,PreviousName_5.CONDATE, PreviousName_5.CompanyName,PreviousName_6.CONDATE, PreviousName_6.CompanyName,PreviousName_7.CONDATE, PreviousName_7.CompanyName,PreviousName_8.CONDATE, PreviousName_8.CompanyName,PreviousName_9.CONDATE, PreviousName_9.CompanyName,PreviousName_10.CONDATE, PreviousName_10.CompanyName,ConfStmtNextDueDate, ConfStmtLastMadeUpDate'
CH_COMPANY_COLUMNS=55

# A dd/mm/yyyy date; blank or invalid is NULL. Date32: the oldest live companies were
# incorporated in the 1850s.
chd() { printf "toDate32(parseDateTime64InJodaSyntaxOrNull(c%s, 'dd/MM/yyyy'))" "$1"; }

# ch_company_select <file inside the zip, as 'zip :: member'> <snapshot date YYYY-MM-DD>
ch_company_select() {
    local src="$1" snap="$2" i names=() dates=()
    for i in $(seq 0 9); do
        dates+=("c$((34 + 2 * i))"); names+=("c$((35 + 2 * i))")
    done
    local IFS=,
    cat <<SQL
SELECT
    c2 AS company_number,
    c1 AS company_name,
    c11 AS company_category,
    c12 AS company_status,
    c13 AS country_of_origin,
    $(chd 15) AS incorporation_date,
    $(chd 14) AS dissolution_date,
    c3 AS reg_address_care_of,
    c4 AS reg_address_po_box,
    c5 AS reg_address_line_1,
    c6 AS reg_address_line_2,
    c7 AS reg_address_post_town,
    c8 AS reg_address_county,
    c9 AS reg_address_country,
    c10 AS reg_address_postcode,
    arrayFilter(x -> x != '' AND x != 'None Supplied', [c27, c28, c29, c30]) AS sic_codes,
    toUInt8OrNull(c16) AS accounts_ref_day,
    toUInt8OrNull(c17) AS accounts_ref_month,
    $(chd 18) AS accounts_next_due,
    $(chd 19) AS accounts_last_made_up,
    c20 AS accounts_category,
    $(chd 21) AS returns_next_due,
    $(chd 22) AS returns_last_made_up,
    $(chd 54) AS confirmation_statement_next_due,
    $(chd 55) AS confirmation_statement_last_made_up,
    toUInt32OrZero(c23) AS mortgage_charges,
    toUInt32OrZero(c24) AS mortgages_outstanding,
    toUInt32OrZero(c25) AS mortgages_part_satisfied,
    toUInt32OrZero(c26) AS mortgages_satisfied,
    toUInt32OrZero(c31) AS general_partners,
    toUInt32OrZero(c32) AS limited_partners,
    arrayFilter(x -> x != '', [${names[*]}]) AS previous_names,
    arrayMap(x -> toDate32(parseDateTime64InJodaSyntaxOrNull(x, 'dd/MM/yyyy')),
             arraySlice([${dates[*]}], 1, length(previous_names))) AS previous_name_dates,
    toDate('$snap') AS snapshot_date
FROM file('$src', CSV, '$(ch_company_structure)')
WHERE c2 != ''
SETTINGS input_format_csv_skip_first_lines = 1, input_format_csv_allow_variable_number_of_columns = 1
SQL
}

# The file has stray blank lines - the July 2026 one has one after a company whose last previous
# name contains a line break - and a CSV reader takes a blank line for a row of one empty field
# and stops. So rows are read with a variable number of columns allowed, the blank ones dropped
# (WHERE c2 != ''), and this counts both kinds, plus any row that has no company number but is
# not blank, which would be a malformed record and stops the build: "<rows>\t<blank>\t<bad>".
ch_company_structure() { seq 1 "$CH_COMPANY_COLUMNS" | sed 's/.*/c& String/' | paste -sd, -; }
ch_company_count_select() {
    cat <<SQL
SELECT countIf(c2 != ''),
       countIf(c2 = '' AND arrayStringConcat([$(seq 1 $CH_COMPANY_COLUMNS | sed 's/^/c/' | paste -sd, -)]) = ''),
       countIf(c2 = '' AND arrayStringConcat([$(seq 1 $CH_COMPANY_COLUMNS | sed 's/^/c/' | paste -sd, -)]) != '')
FROM file('$1', CSV, '$(ch_company_structure)')
SETTINGS input_format_csv_skip_first_lines = 1, input_format_csv_allow_variable_number_of_columns = 1
SQL
}

################################################################################
# PSC
################################################################################

# Fields of the data object, extracted once per row from the raw `data` JSON.
ch_psc_select() {
    local src="$1" snap="$2"
    cat <<SQL
WITH
    JSONExtractRaw(json, 'data') AS d,
    JSONExtractString(d, 'kind') AS k,
    JSONExtractRaw(d, 'address') AS a,
    JSONExtractRaw(d, 'principal_office_address') AS po,
    JSONExtractRaw(d, 'identification') AS idn,
    JSONExtractRaw(d, 'identity_verification_details') AS idv,
    JSONExtractString(d, 'links', 'self') AS self
SELECT
    JSONExtractString(json, 'company_number') AS company_number,
    splitByChar('/', self)[-1] AS psc_id,
    k AS kind,
    JSONExtractString(d, 'name') AS name,
    JSONExtractString(d, 'name_elements', 'title') AS name_title,
    JSONExtractString(d, 'name_elements', 'forename') AS name_forename,
    JSONExtractString(d, 'name_elements', 'middle_name') AS name_middle_name,
    JSONExtractString(d, 'name_elements', 'surname') AS name_surname,
    JSONExtractString(d, 'nationality') AS nationality,
    JSONExtractString(d, 'country_of_residence') AS country_of_residence,
    nullIf(toUInt16(JSONExtractUInt(d, 'date_of_birth', 'year')), 0) AS birth_year,
    nullIf(toUInt8(JSONExtractUInt(d, 'date_of_birth', 'month')), 0) AS birth_month,
    toDate32OrNull(JSONExtractString(d, 'notified_on')) AS notified_on,
    toDate32OrNull(JSONExtractString(d, 'ceased_on')) AS ceased_on,
    JSONExtract(d, 'natures_of_control', 'Array(String)') AS natures_of_control,
    JSONExtractString(a, 'premises') AS address_premises,
    JSONExtractString(a, 'address_line_1') AS address_line_1,
    JSONExtractString(a, 'address_line_2') AS address_line_2,
    JSONExtractString(a, 'locality') AS address_locality,
    JSONExtractString(a, 'region') AS address_region,
    JSONExtractString(a, 'postal_code') AS address_postal_code,
    JSONExtractString(a, 'country') AS address_country,
    JSONExtractString(a, 'care_of') AS address_care_of,
    JSONExtractString(a, 'po_box') AS address_po_box,
    JSONExtractString(idn, 'legal_form') AS legal_form,
    JSONExtractString(idn, 'legal_authority') AS legal_authority,
    JSONExtractString(idn, 'place_registered') AS place_registered,
    JSONExtractString(idn, 'country_registered') AS country_registered,
    JSONExtractString(idn, 'registration_number') AS registration_number,
    JSONExtractString(po, 'premises') AS principal_office_premises,
    JSONExtractString(po, 'address_line_1') AS principal_office_line_1,
    JSONExtractString(po, 'address_line_2') AS principal_office_line_2,
    JSONExtractString(po, 'locality') AS principal_office_locality,
    JSONExtractString(po, 'region') AS principal_office_region,
    JSONExtractString(po, 'postal_code') AS principal_office_postal_code,
    JSONExtractString(po, 'country') AS principal_office_country,
    if(JSONHas(d, 'is_sanctioned'), JSONExtractBool(d, 'is_sanctioned'), NULL) AS is_sanctioned,
    JSONExtractBool(d, 'ceased') OR ceased_on IS NOT NULL AS ceased,
    toDate32OrNull(substring(JSONExtractString(idv, 'identity_verified_on'), 1, 10)) AS identity_verified_on,
    toDate32OrNull(substring(JSONExtractString(idv, 'appointment_verification_start_on'), 1, 10)) AS verification_start_on,
    -- 9999-12-31 means open-ended; that is NULL here.
    toDate32OrNull(nullIf(substring(JSONExtractString(idv, 'appointment_verification_end_on'), 1, 10), '9999-12-31')) AS verification_end_on,
    toDate32OrNull(substring(JSONExtractString(idv, 'appointment_verification_statement_date'), 1, 10)) AS verification_statement_date,
    toDate32OrNull(substring(JSONExtractString(idv, 'appointment_verification_statement_due_on'), 1, 10)) AS verification_statement_due_on,
    JSONExtractString(idv, 'authorised_corporate_service_provider_name') AS verified_by_acsp,
    JSONExtract(idv, 'anti_money_laundering_supervisory_bodies', 'Array(String)') AS acsp_supervisory_bodies,
    splitByChar('/', JSONExtractString(d, 'links', 'persons_with_significant_control', 'notifications'))[3] AS notifications_id,
    toDate('$snap') AS snapshot_date
FROM file('$src', JSONAsString)
WHERE k LIKE '%person-with-significant-control' OR k LIKE '%beneficial-owner'
SQL
}

ch_psc_statements_select() {
    local src="$1" snap="$2"
    cat <<SQL
WITH
    JSONExtractRaw(json, 'data') AS d,
    JSONExtractString(d, 'kind') AS k
SELECT
    JSONExtractString(json, 'company_number') AS company_number,
    if(k = 'exemptions', '', splitByChar('/', JSONExtractString(d, 'links', 'self'))[-1]) AS statement_id,
    k AS kind,
    JSONExtractString(d, 'statement') AS statement,
    toDate32OrNull(JSONExtractString(d, 'notified_on')) AS notified_on,
    toDate32OrNull(JSONExtractString(d, 'ceased_on')) AS ceased_on,
    JSONExtractString(d, 'linked_psc_name') AS linked_psc_name,
    JSONExtractString(d, 'restrictions_notice_withdrawal_reason') AS restrictions_notice_withdrawal_reason,
    arrayMap(x -> JSONExtractString(x.2, 'exemption_type'), JSONExtractKeysAndValuesRaw(d, 'exemptions')) AS exemption_types,
    if(k = 'exemptions', JSONExtractRaw(d, 'exemptions'), '') AS exemptions,
    toDate('$snap') AS snapshot_date
FROM file('$src', JSONAsString)
WHERE k IN ('persons-with-significant-control-statement', 'exemptions')
SQL
}

# ch_psc_totals_select <src> - the totals record and a count of every line by what it is, so the
# build can hold the file to its own totals: "<psc>\t<statements>\t<exemptions>\t<generated_at>
# \t<psc lines>\t<statement lines>\t<exemption lines>\t<other lines>".
ch_psc_totals_select() {
    cat <<SQL
WITH JSONExtractString(json, 'data', 'kind') AS k
SELECT
    anyIf(JSONExtractUInt(json, 'data', 'persons_of_significant_control_count'), k LIKE 'totals#%'),
    anyIf(JSONExtractUInt(json, 'data', 'statements_count'), k LIKE 'totals#%'),
    anyIf(JSONExtractUInt(json, 'data', 'exemptions_count'), k LIKE 'totals#%'),
    anyIf(JSONExtractString(json, 'data', 'generated_at'), k LIKE 'totals#%'),
    countIf(k LIKE '%person-with-significant-control' OR k LIKE '%beneficial-owner'),
    countIf(k = 'persons-with-significant-control-statement'),
    countIf(k = 'exemptions'),
    countIf(NOT (k LIKE '%person-with-significant-control' OR k LIKE '%beneficial-owner'
                 OR k IN ('persons-with-significant-control-statement', 'exemptions') OR k LIKE 'totals#%'))
FROM file('$1', JSONAsString)
SQL
}

################################################################################
# Builds
################################################################################

# ch_record <product> <snapshot> <file> <table> <source rows> <rows> - one ledger row, written
# after the swap: a crash in between costs a repeated build, never a double count.
ch_record() {
    printf '%s\t%s\t%s\t%s\t%s\t%s\t%s\n' "$(date -u '+%F %T')" "$@" \
        | ch --query "INSERT INTO \`$DB\`.companies_house_builds (loaded_at, product, snapshot_date, file, \`table\`, source_rows, rows) FORMAT TabSeparated"
}

# ch_last_snapshot <product> - the snapshot date of the newest build of that product, or empty.
ch_last_snapshot() {
    ch_query "SELECT if(count() = 0, '', toString(max(snapshot_date))) FROM \`$DB\`.companies_house_builds WHERE product = '$1'"
}

# ch_psc_run [force]
ch_psc_run() {
    local force="${1:-0}" page name snap zip member src totals t_psc t_st t_ex gen n_psc n_st n_ex n_other rows staging
    page="$(ch_page en_pscdata.html)" || die "could not read en_pscdata.html"
    name="$(ch_link "$page" 'persons-with-significant-control-snapshot-[0-9]{4}-[0-9]{2}-[0-9]{2}\.zip')"
    snap="$(grep -oE '[0-9]{4}-[0-9]{2}-[0-9]{2}' <<<"$name")"
    if [ "$force" != 1 ] && [ "$(ch_last_snapshot psc)" = "$snap" ]; then
        log "psc: already loaded the snapshot of $snap"
        return 0
    fi
    mkdir -p "$WORK_DIR/src"
    find "$WORK_DIR/src" -maxdepth 1 -name 'persons-with-significant-control-snapshot-*.zip' ! -name "$name" -delete
    zip="$WORK_DIR/src/$name"
    ch_fetch "$name" "$zip"
    member="$(unzip -Z1 "$zip" | grep -E '\.txt$')" || true
    [ "$(grep -c . <<<"$member")" = 1 ] || die "psc: expected one .txt in $name, found: $member"
    src="$zip :: $member"

    totals="$(ch_local --query "$(ch_psc_totals_select "$src")" --output-format TSV)" || die "psc: could not read the totals"
    IFS=$'\t' read -r t_psc t_st t_ex gen n_psc n_st n_ex n_other <<<"$totals"
    log "psc: snapshot of $snap generated $gen: $n_psc PSCs, $n_st statements, $n_ex exemptions; the file states $t_psc, $t_st, $t_ex"
    [ "${t_psc:-0}" -gt 0 ] || die "psc: the file has no totals record"
    [ "$n_psc" = "$t_psc" ] && [ "$n_st" = "$t_st" ] && [ "$n_ex" = "$t_ex" ] \
        || die "psc: the records do not add up to the file's own totals"
    [ "$n_other" = 0 ] || die "psc: $n_other records of a kind this loader does not know; look at data.kind"

    staging="$(create_staging companies_house_psc)"
    ch_insert_local "$staging" "$(ch_psc_select "$src" "$snap")" \
        || die "psc: the load failed"
    rows="$(ch_query "SELECT count() FROM \`$DB\`.\`$staging\`")"
    [ "$rows" = "$t_psc" ] || die "psc: staged $rows of the $t_psc PSC records the file states"

    staging="$(create_staging companies_house_psc_statements)"
    ch_insert_local "$staging" "$(ch_psc_statements_select "$src" "$snap")" \
        || die "psc: the statements load failed"
    rows="$(ch_query "SELECT count() FROM \`$DB\`.\`$staging\`")"
    [ "$rows" = "$((t_st + t_ex))" ] || die "psc: staged $rows of the $((t_st + t_ex)) statements and exemptions the file states"

    replace_from_staging companies_house_psc companies_house_psc_staging
    replace_from_staging companies_house_psc_statements companies_house_psc_statements_staging
    ch_record psc "$snap" "$member" companies_house_psc "$t_psc" "$t_psc"
    ch_record psc "$snap" "$member" companies_house_psc_statements "$((t_st + t_ex))" "$rows"
    # Only today's zip is kept; it is what tomorrow's run compares against by name.
    log "psc: loaded the snapshot of $snap"
}

# ch_company_run [force]
ch_company_run() {
    local force="${1:-0}" page name snap zip member hdr counts lines blank bad rows staging
    page="$(ch_page en_output.html)" || die "could not read en_output.html"
    name="$(ch_link "$page" 'BasicCompanyDataAsOneFile-[0-9]{4}-[0-9]{2}-[0-9]{2}\.zip')"
    snap="$(grep -oE '[0-9]{4}-[0-9]{2}-[0-9]{2}' <<<"$name")"
    if [ "$force" != 1 ] && [ "$(ch_last_snapshot companies)" = "$snap" ]; then
        log "companies: already loaded the snapshot of $snap"
        return 0
    fi
    mkdir -p "$WORK_DIR/src"
    find "$WORK_DIR/src" -maxdepth 1 -name 'BasicCompanyDataAsOneFile-*.zip' ! -name "$name" -delete
    zip="$WORK_DIR/src/$name"
    ch_fetch "$name" "$zip"
    member="$(unzip -Z1 "$zip" | grep -E '\.csv$')" || true
    [ "$(grep -c . <<<"$member")" = 1 ] || die "companies: expected one .csv in $name, found: $member"

    # Unpacked rather than piped: `unzip -p | head` dies of SIGPIPE under pipefail.
    rm -rf "$WORK_DIR/src/x"; mkdir -p "$WORK_DIR/src/x"
    unzip -q -o "$zip" "$member" -d "$WORK_DIR/src/x" || die "companies: could not unpack $name"
    hdr="$(head -n 1 "$WORK_DIR/src/x/$member" | tr -d '\r' | sed $'s/^\xEF\xBB\xBF//')"
    [ "$hdr" = "$CH_COMPANY_HEADER" ] || die "companies: the header changed: $hdr"
    counts="$(ch_local --query "$(ch_company_count_select "$WORK_DIR/src/x/$member")" --output-format TSV)" \
        || die "companies: could not count the rows"
    IFS=$'\t' read -r lines blank bad <<<"$counts"
    [ "$bad" = 0 ] || die "companies: $bad rows have no company number but are not blank; the CSV is malformed"
    [ "$blank" = 0 ] || log "companies: skipping $blank blank line(s)"

    staging="$(create_staging companies_house_companies)"
    ch_insert_local "$staging" "$(ch_company_select "$WORK_DIR/src/x/$member" "$snap")" \
        || die "companies: the load failed"
    rows="$(ch_query "SELECT count() FROM \`$DB\`.\`$staging\`")"
    [ "$rows" = "$lines" ] || die "companies: staged $rows of the $lines rows in the file"
    [ "$rows" -ge "${CH_MIN_COMPANIES:-5000000}" ] || die "companies: only $rows companies; refusing to replace the table"
    replace_from_staging companies_house_companies "$staging"
    ch_record companies "$snap" "$member" companies_house_companies "$lines" "$rows"
    rm -rf "$WORK_DIR/src/x"
    log "companies: loaded the snapshot of $snap"
}
