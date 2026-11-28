#!/usr/bin/env bash
# runner: inline
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init

L="\`$DB\`.gleif_files"
newest() { printf "(SELECT argMax(%s, loaded_at) FROM $L WHERE kind = '%s')" "$2" "$1"; }

# 3,510,704 LEIs, 494,291 relationships, 6,513,454 exceptions on 2026-11-28; the index only grows.
assert_min_rows gleif_lei 3400000
assert_min_rows gleif_relationships 450000
assert_min_rows gleif_reporting_exceptions 6000000
assert_min_rows gleif_lei_mappings 10000000

# Against the source's own numbers: each golden-copy table holds exactly the record count the
# publishes API stated for the file it was built from, and the ledger's row says so.
for spec in lei2:gleif_lei rr:gleif_relationships repex:gleif_reporting_exceptions; do
    k="${spec%%:*}"; t="${spec#*:}"
    assert_query "$t holds the record count GLEIF stated for its golden copy" "
        SELECT (SELECT count() FROM \`$DB\`.$t) = $(newest "$k" stated_rows)
           AND $(newest "$k" stated_rows) = $(newest "$k" rows)"
    assert_query "$t is one golden copy, the one the ledger names" "
        SELECT (SELECT uniqExact(publish_date) FROM \`$DB\`.$t) = 1
           AND (SELECT toString(any(publish_date)) FROM \`$DB\`.$t) = $(newest "$k" source_version)"
done
# The golden copy is republished three times a day. Four days covers a missed cron and a weekend.
assert_query "the golden copy is less than four days old" "
    SELECT min(publish_date) >= now() - INTERVAL 4 DAY FROM \`$DB\`.gleif_lei"
for m in isin-lei:ISIN bic-lei:BIC mic-lei:MIC oc-lei:OpenCorporates; do
    k="${m%%:*}"; s="${m#*:}"
    assert_query "the $s mappings match the ledger's row for $k" "
        SELECT (SELECT count() FROM \`$DB\`.gleif_lei_mappings WHERE scheme = '$s') = $(newest "$k" rows)"
done
# ANNA publishes daily, SWIFT monthly, OpenCorporates every two weeks.
assert_query "the ISIN mapping is less than a week old" "
    SELECT max(published) >= now() - INTERVAL 7 DAY FROM \`$DB\`.gleif_lei_mappings WHERE scheme = 'ISIN'"
assert_query "the BIC and MIC mappings are less than three months old" "
    SELECT min(p) >= now() - INTERVAL 92 DAY FROM (
        SELECT max(published) AS p FROM \`$DB\`.gleif_lei_mappings WHERE scheme IN ('BIC', 'MIC') GROUP BY scheme)"

assert_unique gleif_lei lei
assert_unique gleif_reporting_exceptions "lei, category"
# Columns are read by position after resolving each name in the header; a column shifted all
# the same would put something else in the LEI. ISO 17442 makes the last two characters a
# mod-97 check (as IBAN does): 256 of 3.5 M fail it on 2026-11-28, the pre-standard LEIs of 2012.
assert_query "every LEI is 20 characters, 18 alphanumeric and two check digits" "
    SELECT countIf(NOT match(lei, '^[A-Z0-9]{18}[0-9]{2}\$')) = 0 FROM \`$DB\`.gleif_lei"
assert_query "almost every LEI passes the ISO 17442 check digits" "
    SELECT countIf(arrayFold((acc, d) -> toUInt64((acc * 10 + d) % 97),
        arrayMap(x -> toUInt64(x), splitByString('', arrayStringConcat(
            arrayMap(c -> if(c >= 'A', toString(ascii(c) - 55), c), splitByString('', lei))))),
        toUInt64(0)) != 1) < 1000 FROM \`$DB\`.gleif_lei"
assert_query "legal names and countries are filled in" "
    SELECT countIf(legal_name = '') = 0 AND countIf(legal_country = '') < 100 FROM \`$DB\`.gleif_lei"
assert_query "statuses are the CDF's" "
    SELECT countIf(entity_status NOT IN ('ACTIVE', 'INACTIVE', 'NULL')) = 0
       AND countIf(registration_status NOT IN ('ISSUED', 'LAPSED', 'RETIRED', 'MERGED', 'ANNULLED',
           'DUPLICATE', 'PENDING_TRANSFER', 'PENDING_ARCHIVAL', 'TRANSFERRED', 'PENDING_VALIDATION')) = 0
    FROM \`$DB\`.gleif_lei"
assert_query "every LEI has an issue date no later than its last update" "
    SELECT countIf(initial_registration_date IS NULL OR last_update_date IS NULL
                   OR initial_registration_date > last_update_date + INTERVAL 1 DAY) = 0
    FROM \`$DB\`.gleif_lei"
assert_query "the index starts in 2012" "
    SELECT toYear(min(initial_registration_date)) = 2012 FROM \`$DB\`.gleif_lei"

# Relationships and exceptions are about LEIs in the index; 4 relationships of 494,291 point at
# a parent the golden copy does not carry (2026-11-28).
assert_query "every relationship's child is in gleif_lei" "
    SELECT count() = 0 FROM \`$DB\`.gleif_relationships
    WHERE start_lei NOT IN (SELECT lei FROM \`$DB\`.gleif_lei)"
assert_query "almost every relationship's parent is in gleif_lei" "
    SELECT count() < 100 FROM \`$DB\`.gleif_relationships
    WHERE end_lei NOT IN (SELECT lei FROM \`$DB\`.gleif_lei)"
assert_query "relationship types are the six RR-CDF types" "
    SELECT countIf(relationship_type NOT IN ('IS_DIRECTLY_CONSOLIDATED_BY', 'IS_ULTIMATELY_CONSOLIDATED_BY',
        'IS_INTERNATIONAL_BRANCH_OF', 'IS_FUND-MANAGED_BY', 'IS_SUBFUND_OF', 'IS_FEEDER_TO')) = 0
    FROM \`$DB\`.gleif_relationships"
assert_query "every reporting exception is about an LEI in gleif_lei, with a reason" "
    SELECT countIf(lei NOT IN (SELECT lei FROM \`$DB\`.gleif_lei)) = 0 AND countIf(empty(reasons)) = 0
    FROM \`$DB\`.gleif_reporting_exceptions"

assert_query "all four mapping schemes are present" "
    SELECT arraySort(groupUniqArray(scheme)) = ['BIC', 'ISIN', 'MIC', 'OpenCorporates']
    FROM \`$DB\`.gleif_lei_mappings"
assert_query "ISINs and BICs are well formed" "
    SELECT countIf(scheme = 'ISIN' AND NOT match(identifier, '^[A-Z]{2}[A-Z0-9]{9}[0-9]\$')) = 0
       AND countIf(scheme = 'BIC' AND NOT match(identifier, '^[A-Z0-9]{8}([A-Z0-9]{3})?\$')) = 0
    FROM \`$DB\`.gleif_lei_mappings"
assert_query "mapped LEIs are in gleif_lei" "
    SELECT countIf(lei NOT IN (SELECT lei FROM \`$DB\`.gleif_lei)) < 1000 FROM \`$DB\`.gleif_lei_mappings"

monitor_finish
