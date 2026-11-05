# World Development Indicators, the World Bank's cross-country macro panel.
# https://datatopics.worldbank.org/world-development-indicators/
#
# One 283 MB zip holding six CSVs, no credentials, no rate limit. The Bank republishes the whole
# archive a few times a year (April, July, September and December releases, plus corrections), and
# a release restates history rather than appending to it: a country's 1994 GDP can change in 2026
# when its statistical office rebases. So this is a whole-table replace every time, not an append.
# There is no ledger of units, because there is only ever one unit - the release.
#
# The files are wide and the table is long. WDICSV.csv is 398,468 rows of
# (country, indicator) against 66 year columns, 34% populated. Stored as published it would be a
# schema change every January, a query naming a year naming a column, and 17 million empty cells.
# Unpivoted it is 9 million rows of (indicator, country, year, value), which is the same data in
# the shape every question about it has.
#
# Every file has a UTF-8 BOM. ClickHouse's CSVWithNames matches columns by name, and a name that
# does not match is not an error - it is an empty column. The BOM is glued to the first header
# field, so `Country Code` silently becomes `﻿Country Code`, and the first column of every
# table would have loaded as empty strings with nothing to show for it. wdi_unpack strips it, and
# wdi_check_header fails the load if the header is not what this code was written against.
#
# The licence is per indicator and is read from the data. WDI is CC BY 4.0 except where a third
# party's terms apply - today that is six SIPRI military series. Rather than hardcode six codes,
# wdi_restricted_codes takes every indicator whose License Type does not begin "CC BY" and the
# unpivot excludes them, so a series the Bank restricts next year is excluded the first time it is
# loaded rather than the first time somebody notices.

WDI_URL="${WDI_URL:-https://databank.worldbank.org/data/download/WDI_CSV.zip}"

# The headers this loader was written against. A new column is fine - it is ignored - but a
# renamed or removed one is not, and silently reading it as empty is the failure mode that makes
# a dataset wrong instead of absent.
WDI_HEAD_CSV="Country Name,Country Code,Indicator Name,Indicator Code"
WDI_HEAD_COUNTRY="Country Code,Short Name,Table Name,Long Name,2-alpha code,Currency Unit"
WDI_HEAD_SERIES="Series Code,Topic,Indicator Name,Short definition,Long definition"
WDI_HEAD_FOOTNOTE="CountryCode,SeriesCode,Year,DESCRIPTION"

# wdi_unpack <zip> <dir> - unpack and strip the BOM from every CSV.
wdi_unpack() {
    local zip="$1" dir="$2" f
    rm -rf "$dir"; mkdir -p "$dir"
    unzip -o -q "$zip" -d "$dir" || die "could not unpack $zip"
    for f in "$dir"/*.csv; do
        [ -e "$f" ] || die "the zip held no CSV files"
        # In place, first line only. sed -i rewrites the file, which for the 190 MB WDICSV is one
        # pass and cheaper than teaching every reader below about the BOM.
        sed -i '1s/^\xEF\xBB\xBF//' "$f"
    done
}

# wdi_check_header <file> <expected prefix> - the header starts with the columns we rely on.
wdi_check_header() {
    local f="$1" want="$2" got
    got="$(head -1 "$f" | tr -d '\r' | sed 's/"//g' | cut -d, -f1-"$(awk -F, '{print NF}' <<<"$want")")"
    [ "$got" = "$want" ] || die "$(basename "$f"): header changed
  expected: $want
  found:    $got"
}

# wdi_years <csv> - the year columns, in file order. Derived rather than hardcoded so that next
# year's release, which adds a column, loads without an edit.
wdi_years() {
    head -1 "$1" | tr -d '\r' | sed 's/"//g' | cut -d, -f5- | tr ',' '\n' | grep -E '^[0-9]{4}$'
}

# wdi_restricted_codes <series csv> - indicators whose licence does not permit redistribution.
#
# "CC BY-4.0" and "CC BY 3.0 IGO" do; "SIPRI terms and conditions" does not. The test is the
# prefix, so anything the Bank adds that is not a CC BY variant is excluded by default - the safe
# direction for a dataset that is republished publicly.
wdi_restricted_codes() {
    python3 - "$1" <<'PY'
import csv, sys
with open(sys.argv[1], encoding="utf-8", newline="") as f:
    for r in csv.DictReader(f):
        lic = (r.get("License Type") or "").strip()
        if not lic.upper().startswith("CC BY"):
            print(r["Series Code"])
PY
}

# wdi_select_observations <csv> <restricted codes, newline separated>
#
# The unpivot. Two parallel arrays array-joined together - one of the year numbers, one of the
# row's values - which ClickHouse pairs positionally. The same shape opsd uses, for the same
# reason: it turns 66 columns into 66 rows without naming a column twice.
wdi_select_observations() {
    local csv="$1" restricted="$2" years ylist vals structure excl
    years="$(wdi_years "$csv")"
    [ -n "$years" ] || die "no year columns found in $(basename "$csv")"
    ylist="$(tr '\n' ' ' <<<"$years" | sed 's/ $//; s/ /, /g')"
    vals="$(awk '{printf "%s`%s`", (NR>1 ? ", " : ""), $1}' <<<"$years")"
    structure="\`Country Name\` String, \`Country Code\` String, \`Indicator Name\` String, \`Indicator Code\` String, $(awk '{printf "%s`%s` Nullable(Float64)", (NR>1 ? ", " : ""), $1}' <<<"$years")"
    if [ -n "$restricted" ]; then
        excl="AND \`Indicator Code\` NOT IN ('$(tr '\n' '|' <<<"$restricted" | sed 's/|$//; s/|/'"'"', '"'"'/g')')"
    else
        excl=""
    fi
    cat <<SQL
SELECT
    \`Indicator Code\` AS indicator_code,
    \`Country Code\` AS country_code,
    y AS year,
    v AS value
FROM file('$csv', CSVWithNames, '$structure')
ARRAY JOIN [$ylist] AS y, [$vals] AS v
WHERE v IS NOT NULL $excl
SQL
}

# wdi_select_countries <csv>
#
# is_aggregate is derived here rather than stored upstream: the World Bank leaves Region empty for
# its 48 regional, income and lending aggregates and fills it for all 217 real economies. That is
# the only thing in the file that separates 'World' from 'Belgium', and getting it wrong is how a
# population total comes out at five times the population.
wdi_select_countries() {
    local csv="$1"
    cat <<SQL
SELECT
    \`Country Code\` AS country_code,
    trim(Region) = '' AS is_aggregate,
    \`Short Name\` AS short_name,
    \`Table Name\` AS table_name,
    \`Long Name\` AS long_name,
    \`2-alpha code\` AS iso2_code,
    \`Currency Unit\` AS currency_unit,
    Region AS region,
    \`Income Group\` AS income_group,
    \`Lending category\` AS lending_category,
    \`Other groups\` AS other_groups,
    \`Special Notes\` AS special_notes,
    \`National accounts base year\` AS national_accounts_base_year,
    \`National accounts reference year\` AS national_accounts_reference_year,
    \`SNA price valuation\` AS sna_price_valuation,
    \`System of National Accounts\` AS system_of_national_accounts,
    \`Alternative conversion factor\` AS alternative_conversion_factor,
    \`PPP survey year\` AS ppp_survey_year,
    \`Balance of Payments Manual in use\` AS balance_of_payments_manual,
    \`External debt Reporting status\` AS external_debt_reporting_status,
    \`System of trade\` AS system_of_trade,
    \`Government Accounting concept\` AS government_accounting_concept,
    \`IMF data dissemination standard\` AS imf_data_dissemination_standard,
    \`Latest population census\` AS latest_population_census,
    \`Latest household survey\` AS latest_household_survey,
    \`Source of most recent Income and expenditure data\` AS source_of_income_and_expenditure_data,
    \`Vital registration complete\` AS vital_registration_complete,
    \`Latest agricultural census\` AS latest_agricultural_census,
    \`Latest industrial data\` AS latest_industrial_data,
    \`Latest trade data\` AS latest_trade_data,
    \`Latest water withdrawal data\` AS latest_water_withdrawal_data
FROM file('$csv', CSVWithNames, '$(wdi_country_structure)')
WHERE \`Country Code\` != ''
SQL
}

# Every column of WDICountry.csv as a String. Declared rather than inferred because inference
# reads a sample and commits: a column that is numeric for the first few hundred economies and
# textual afterwards ('1995', then '1995/96') fails the load a long way in.
wdi_country_structure() {
    local c=(
        "Country Code" "Short Name" "Table Name" "Long Name" "2-alpha code" "Currency Unit"
        "Special Notes" "Region" "Income Group" "WB-2 code" "National accounts base year"
        "National accounts reference year" "SNA price valuation" "Lending category" "Other groups"
        "System of National Accounts" "Alternative conversion factor" "PPP survey year"
        "Balance of Payments Manual in use" "External debt Reporting status" "System of trade"
        "Government Accounting concept" "IMF data dissemination standard" "Latest population census"
        "Latest household survey" "Source of most recent Income and expenditure data"
        "Vital registration complete" "Latest agricultural census" "Latest industrial data"
        "Latest trade data" "Latest water withdrawal data"
    )
    local out="" n
    for n in "${c[@]}"; do out+="${out:+, }\`$n\` String"; done
    printf '%s' "$out"
}

wdi_select_series() {
    local csv="$1" c=(
        "Series Code" "Topic" "Indicator Name" "Short definition" "Long definition"
        "Unit of measure" "Periodicity" "Base Period" "Other notes" "Aggregation method"
        "Limitations and exceptions" "Notes from original source" "General comments" "Source"
        "Statistical concept and methodology" "Development relevance" "Related source links"
        "Other web links" "Related indicators" "License Type"
    )
    local structure="" n
    for n in "${c[@]}"; do structure+="${structure:+, }\`$n\` String"; done
    cat <<SQL
SELECT
    \`Series Code\` AS indicator_code,
    Topic AS topic,
    \`Indicator Name\` AS indicator_name,
    \`Short definition\` AS short_definition,
    \`Long definition\` AS long_definition,
    \`Unit of measure\` AS unit_of_measure,
    Periodicity AS periodicity,
    \`Base Period\` AS base_period,
    \`Other notes\` AS other_notes,
    \`Aggregation method\` AS aggregation_method,
    \`Limitations and exceptions\` AS limitations_and_exceptions,
    \`Notes from original source\` AS notes_from_original_source,
    \`General comments\` AS general_comments,
    Source AS source,
    \`Statistical concept and methodology\` AS statistical_concept_and_methodology,
    \`Development relevance\` AS development_relevance,
    \`Related source links\` AS related_source_links,
    \`Other web links\` AS other_web_links,
    \`Related indicators\` AS related_indicators,
    \`License Type\` AS license_type
FROM file('$csv', CSVWithNames, '$structure')
WHERE \`Series Code\` != ''
SQL
}

# wdi_select_notes <dir> - the three note files unioned into one table.
#
# The year field is not clean, and both ways it is dirty are silent. The source writes it as
# 'YR2004', but 28,925 of the 850,111 footnote rows pad it to 'YR2005    ' and 92 write it
# lowercase as 'yr2005'. substring(Year, 3) on the padded form gives '2005    ', which
# toUInt16OrZero reads as 0 - a note that quietly belongs to no year - and a LIKE 'YR%' filter
# drops the lowercase ones without saying so. Both were caught by the monitor asserting that an
# observation note has all three of its keys, which is why that assertion exists.
#
# Pulling the four digits out with a regex is immune to the padding, the case and any other
# prefix the Bank invents, and requiring the extract to be non-empty drops a genuinely unparseable
# row loudly rather than filing it under year zero.
wdi_select_notes() {
    local dir="$1" restricted="${2:-}" excl=""
    # A note annotates an observation. Where the observation is not loaded - the SIPRI series -
    # the note is about nothing, and "SIPRI estimate" against a country-year that does not exist
    # here is worse than silence. The series table is where the absence is explained.
    if [ -n "$restricted" ]; then
        excl="AND SeriesCode NOT IN ('$(tr '\n' '|' <<<"$restricted" | sed 's/|$//; s/|/'"'"', '"'"'/g')')"
    fi
    cat <<SQL
SELECT 'observation' AS scope, SeriesCode AS indicator_code, CountryCode AS country_code,
       toUInt16OrZero(extract(Year, '([0-9]{4})')) AS year, DESCRIPTION AS note
FROM file('$dir/WDIfootnote.csv', CSVWithNames,
          'CountryCode String, SeriesCode String, Year String, DESCRIPTION String')
WHERE SeriesCode != '' AND extract(Year, '([0-9]{4})') != '' $excl
UNION ALL
SELECT 'country_series', SeriesCode, CountryCode, toUInt16(0), DESCRIPTION
FROM file('$dir/WDIcountry-series.csv', CSVWithNames,
          'CountryCode String, SeriesCode String, DESCRIPTION String')
WHERE SeriesCode != '' $excl
UNION ALL
SELECT 'series_time', SeriesCode, '', toUInt16OrZero(extract(Year, '([0-9]{4})')), DESCRIPTION
FROM file('$dir/WDIseries-time.csv', CSVWithNames,
          'SeriesCode String, Year String, DESCRIPTION String')
WHERE SeriesCode != '' AND extract(Year, '([0-9]{4})') != '' $excl
SQL
}

# wdi_replace <table> <select> <minimum rows>
# Build the new version in a staging table, check it is not short, then swap. The minimum is the
# point of this: a release that unpacks but parses to nothing would otherwise replace a good table
# with an empty one, which is the failure this whole collection is arranged to prevent.
wdi_replace() {
    local t="$1" sel="$2" min="$3" s qid rows
    s="$(create_staging "$t")"
    qid="wdi-$t-$(date -u +%s)"
    INSERT_QUERY_ID="$qid" ch_insert_local "$s" "$sel" --max_memory_usage 20000000000 \
        || { ch_query "DROP TABLE IF EXISTS \`$DB\`.\`$s\`"; die "$t: the insert failed"; }
    rows="$(ch_query "SELECT count() FROM \`$DB\`.\`$s\`")"
    if [ "${rows:-0}" -lt "$min" ]; then
        ch_query "DROP TABLE IF EXISTS \`$DB\`.\`$s\`"
        die "$t: only $(printf "%'d" "${rows:-0}") rows, expected at least $(printf "%'d" "$min"); not replacing the table"
    fi
    replace_from_staging "$t" "$s"
    log "$t: $(printf "%'d" "$rows") rows"
}

# wdi_load <dir> - all four tables from an unpacked release.
wdi_load() {
    local dir="$1" restricted n_restricted
    wdi_check_header "$dir/WDICSV.csv"      "$WDI_HEAD_CSV"
    wdi_check_header "$dir/WDICountry.csv"  "$WDI_HEAD_COUNTRY"
    wdi_check_header "$dir/WDISeries.csv"   "$WDI_HEAD_SERIES"
    wdi_check_header "$dir/WDIfootnote.csv" "$WDI_HEAD_FOOTNOTE"

    restricted="$(wdi_restricted_codes "$dir/WDISeries.csv")"
    n_restricted="$(grep -c . <<<"$restricted" || true)"
    log "$(wdi_years "$dir/WDICSV.csv" | wc -l) year columns, $(( $(wc -l < "$dir/WDICSV.csv") - 1 )) series-country rows"
    [ "${n_restricted:-0}" = 0 ] \
        || log "excluding $n_restricted indicator(s) whose licence is not CC BY: $(tr '\n' ' ' <<<"$restricted")"

    # Metadata first, so that if the observation load fails the series table still explains what
    # is missing and why.
    wdi_replace world_bank_wdi_series    "$(wdi_select_series    "$dir/WDISeries.csv")"  1000
    wdi_replace world_bank_wdi_countries "$(wdi_select_countries "$dir/WDICountry.csv")" 200
    wdi_replace world_bank_wdi_notes     "$(wdi_select_notes     "$dir" "$restricted")"  100000
    wdi_replace world_bank_wdi           "$(wdi_select_observations "$dir/WDICSV.csv" "$restricted")" 5000000
}
