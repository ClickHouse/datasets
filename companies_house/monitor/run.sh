#!/usr/bin/env bash
# runner: inline
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init

# Each table against the newest build that wrote it, and the build against the source's own
# count: the totals record at the end of the PSC file, and the rows of the company CSV.
for t in companies_house_companies companies_house_psc companies_house_psc_statements; do
    assert_query "$t holds what the newest build loaded, and that is everything the source states" "
        WITH (SELECT max(loaded_at) FROM \`$DB\`.companies_house_builds WHERE \`table\` = '$t') AS newest
        SELECT (SELECT rows FROM \`$DB\`.companies_house_builds WHERE \`table\` = '$t' AND loaded_at = newest)
             = (SELECT count() FROM \`$DB\`.\`$t\`)
           AND (SELECT rows = source_rows FROM \`$DB\`.companies_house_builds WHERE \`table\` = '$t' AND loaded_at = newest)"
done

# The PSC snapshot is replaced every day and the company snapshot every month.
assert_query "the PSC snapshot is at most four days old" "
    SELECT max(snapshot_date) >= today() - 4 FROM \`$DB\`.companies_house_psc"
assert_query "the company snapshot is from this month or last" "
    SELECT max(snapshot_date) >= toStartOfMonth(today()) - INTERVAL 1 MONTH FROM \`$DB\`.companies_house_companies"
assert_query "each table holds one snapshot" "
    SELECT (SELECT uniqExact(snapshot_date) FROM \`$DB\`.companies_house_psc) = 1
       AND (SELECT uniqExact(snapshot_date) FROM \`$DB\`.companies_house_companies) = 1"

# Sizes on 2026-11-28: 15,264,666 PSC records (11.2 M companies), 938,110 statements and
# exemptions; the July 2026 company snapshot had 5,734,779 companies. Both registers only grow.
assert_min_rows companies_house_psc 14000000
assert_min_rows companies_house_psc_statements 800000
assert_min_rows companies_house_companies 5000000

assert_unique companies_house_companies company_number "one row per company"
assert_unique companies_house_psc "company_number, psc_id" "one row per PSC record"
assert_query "company numbers are eight characters" "
    SELECT countIf(length(company_number) != 8) = 0 FROM \`$DB\`.companies_house_companies"
assert_query "PSC company numbers are eight characters" "
    SELECT countIf(length(company_number) != 8) = 0 FROM \`$DB\`.companies_house_psc"

# The kinds: a new one would be a record the loader does not understand.
assert_query "PSC kinds are the eight known ones" "
    SELECT countIf(kind NOT IN (
        'individual-person-with-significant-control', 'corporate-entity-person-with-significant-control',
        'legal-person-person-with-significant-control', 'super-secure-person-with-significant-control',
        'individual-beneficial-owner', 'corporate-entity-beneficial-owner',
        'legal-person-beneficial-owner', 'super-secure-beneficial-owner')) = 0
    FROM \`$DB\`.companies_house_psc"
assert_query "individuals are about nine in ten PSC records" "
    SELECT countIf(kind = 'individual-person-with-significant-control') / count() BETWEEN 0.85 AND 0.97
    FROM \`$DB\`.companies_house_psc"
# Fields extracted from the wrong place come back empty; these are filled on nearly every record.
# On 2026-11-28: 5 unnamed, 228 with no nature of control, 363 individuals with no birth year.
assert_query "PSCs have names and natures of control, individuals a birth year" "
    SELECT countIf(name = '' AND kind NOT LIKE 'super-secure%') < 100
       AND countIf(empty(natures_of_control) AND kind NOT LIKE 'super-secure%') / count() < 0.001
       AND countIf(birth_year IS NULL AND kind = 'individual-person-with-significant-control') / count() < 0.001
    FROM \`$DB\`.companies_house_psc"
# As filed: 19 birth years before 1890 (the earliest is year 1) and 7 in the future on 2026-11-28.
assert_query "birth years and months are plausible" "
    SELECT countIf(birth_year < 1890 OR birth_year > toYear(today())) < 200
       AND countIf(birth_month < 1 OR birth_month > 12) = 0
    FROM \`$DB\`.companies_house_psc"
# The regime began on 2016-04-06; a handful of records carry an earlier date as filed, and a few
# a date in the future (2026-12-31 was the latest on 2026-11-28). Overseas entities' beneficial
# owners are left out: their date is when they became an owner, which can be centuries back as
# filed (1083-01-01, 1776-07-04).
assert_query "PSCs were notified after the regime began, nearly all of them" "
    SELECT countIf(notified_on < '2016-04-06') / count() < 0.001
       AND countIf(notified_on > today() + 1) / count() < 0.0001
    FROM \`$DB\`.companies_house_psc WHERE kind NOT LIKE '%beneficial-owner'"
assert_query "ceased PSCs are a minority and none ceased before notified" "
    SELECT countIf(ceased_on IS NOT NULL) / count() BETWEEN 0.05 AND 0.4
       AND countIf(ceased_on < notified_on - 366) / count() < 0.001
    FROM \`$DB\`.companies_house_psc"
assert_query "overseas entities' owners are on OE numbers" "
    SELECT countIf(kind LIKE '%beneficial-owner' AND NOT startsWith(company_number, 'OE')) = 0
    FROM \`$DB\`.companies_house_psc"

# Company snapshot: positional columns shifted would land text in dates and numbers in names.
assert_query "nearly every company has an incorporation date" "
    SELECT countIf(incorporation_date IS NULL) / count() < 0.001 FROM \`$DB\`.companies_house_companies"
# Bodies incorporated by royal charter or statute carry their old dates: 35 before 1800 in the July
# 2026 snapshot, the earliest 1327.
assert_query "incorporation dates are plausible" "
    SELECT countIf(incorporation_date < '1800-01-01') < 100 AND countIf(incorporation_date > today()) = 0
    FROM \`$DB\`.companies_house_companies"
assert_query "statuses are the live ones" "
    SELECT countIf(company_status = 'Active') / count() > 0.85 FROM \`$DB\`.companies_house_companies"
assert_query "SIC codes start with five digits" "
    SELECT countIf(arrayExists(s -> NOT match(s, '^[0-9]{4,5} - '), sic_codes)) / count() < 0.001
    FROM \`$DB\`.companies_house_companies"
assert_query "most live companies have a PSC record" "
    SELECT countIf(company_number IN (SELECT company_number FROM \`$DB\`.companies_house_psc)) / count() > 0.8
    FROM \`$DB\`.companies_house_companies"

monitor_finish
