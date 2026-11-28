#!/usr/bin/env bash
# runner: inline
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init

NEWEST="(SELECT max(loaded_at) FROM \`$DB\`.nppes_files)"

# Every table against the ledger of the newest build, and the ledger against the CSVs. A swap
# that did not happen or a table left over from another build shows here.
for t in nppes_providers nppes_other_names nppes_practice_locations nppes_endpoints; do
    assert_query "$t has the newest build's count" "
        SELECT (SELECT any(table_rows) FROM \`$DB\`.nppes_files WHERE loaded_at = $NEWEST AND \`table\` = '$t')
             = (SELECT count() FROM \`$DB\`.\`$t\`)"
    assert_query "$t: the rows each file contributed add up to the table" "
        SELECT (SELECT sum(loaded_rows) FROM \`$DB\`.nppes_files WHERE loaded_at = $NEWEST AND \`table\` = '$t')
             = (SELECT count() FROM \`$DB\`.\`$t\`)"
    # A weekly file's rows replace the monthly file's for the same NPI, so a file can lose rows
    # but never gain them; and the monthly file, which is most of the table, loses few.
    assert_query "$t: no file contributed more rows than it holds, and the monthly file nearly all" "
        SELECT countIf(loaded_rows > source_rows) = 0
           AND minIf(loaded_rows / source_rows, file LIKE '%_20050523-%') > 0.97
        FROM \`$DB\`.nppes_files WHERE loaded_at = $NEWEST AND \`table\` = '$t'"
done
assert_query "the newest build read a monthly file" "
    SELECT countIf(file LIKE 'npidata_pfile_20050523-%') = 1 FROM \`$DB\`.nppes_files WHERE loaded_at = $NEWEST"
# Weekly files only add NPIs or replace them, so the table holds at least the monthly file.
assert_query "the providers table holds at least every NPI of the monthly file" "
    SELECT (SELECT count() FROM \`$DB\`.nppes_providers)
        >= (SELECT source_rows FROM \`$DB\`.nppes_files WHERE loaded_at = $NEWEST
            AND \`table\` = 'nppes_providers' AND file LIKE 'npidata_pfile_20050523-%')"

# 9,891,116 NPIs in the November 2026 monthly file; CMS issues about 30,000 a month.
assert_min_rows nppes_providers 9500000
assert_min_rows nppes_practice_locations 1000000
assert_min_rows nppes_endpoints 500000
assert_min_rows nppes_other_names 700000
assert_unique nppes_providers npi "one row per NPI"

# The tenth digit of an NPI is a Luhn check digit over 80840 followed by the first nine. A column
# read from the wrong position fails this before anything else.
assert_query "every NPI passes its check digit" "
    SELECT countIf(
        arraySum(arrayMap(i -> if(i % 2 = 0,
                                  if(toUInt8(substring(s, 16 - i, 1)) * 2 > 9, toUInt8(substring(s, 16 - i, 1)) * 2 - 9, toUInt8(substring(s, 16 - i, 1)) * 2),
                                  toUInt8(substring(s, 16 - i, 1))), range(1, 16))) % 10 != 0) = 0
    FROM (SELECT concat('80840', toString(npi)) AS s FROM \`$DB\`.nppes_providers)"
assert_query "NPIs are ten digits starting with 1 or 2" "
    SELECT countIf(npi < 1000000000 OR npi >= 3000000000) = 0 FROM \`$DB\`.nppes_providers"

# Entity types: an empty one is a deactivated NPI, which CMS publishes with nothing but the date.
assert_query "entity types are Individual, Organization, or empty for a deactivated NPI" "
    SELECT countIf(entity_type NOT IN ('Individual', 'Organization', '')) = 0
       AND countIf(entity_type = '' AND deactivation_date IS NULL) = 0
    FROM \`$DB\`.nppes_providers"
assert_query "deactivated NPIs are a few per cent" "
    SELECT countIf(entity_type = '') / count() BETWEEN 0.01 AND 0.08 FROM \`$DB\`.nppes_providers"
# 31 organisations had no legal business name in the November 2026 file; a name column read from
# the wrong position would empty millions.
assert_query "individuals have a last name and organisations a legal name" "
    SELECT countIf(entity_type = 'Individual' AND last_name = '') = 0
       AND countIf(entity_type = 'Organization' AND organization_name = '') < 200
    FROM \`$DB\`.nppes_providers"
assert_query "about four in five NPIs are individuals" "
    SELECT countIf(entity_type = 'Individual') / countIf(entity_type != '') BETWEEN 0.7 AND 0.85
    FROM \`$DB\`.nppes_providers"

# Dates: NPPES began enumerating on 2005-05-23. A date parsed in the wrong order lands outside.
assert_query "enumeration dates are between 2005-05-23 and today" "
    SELECT countIf(enumeration_date < '2005-05-23' OR enumeration_date > today()) = 0
       AND countIf(entity_type != '' AND enumeration_date IS NULL) = 0
    FROM \`$DB\`.nppes_providers"
assert_query "the newest record update is recent" "
    SELECT max(last_update_date) >= today() - 14 FROM \`$DB\`.nppes_providers"

# Taxonomies: the arrays are parallel, and an active provider nearly always has a primary one.
assert_query "taxonomy arrays are parallel" "
    SELECT countIf(length(taxonomy_codes) != length(taxonomy_licenses)
                OR length(taxonomy_codes) != length(taxonomy_license_states)
                OR length(taxonomy_codes) != length(taxonomy_primary)
                OR length(taxonomy_codes) != length(taxonomy_groups)
                OR length(other_ids) != length(other_id_types)
                OR length(other_ids) != length(other_id_issuers)) = 0
    FROM \`$DB\`.nppes_providers"
assert_query "taxonomy codes look like taxonomy codes" "
    SELECT countIf(NOT match(primary_taxonomy, '^[0-9]{3}[0-9A-Z]{6}X\$') AND primary_taxonomy != '') = 0
    FROM \`$DB\`.nppes_providers"
assert_query "nearly every active provider has a primary taxonomy" "
    SELECT countIf(primary_taxonomy = '') / count() < 0.02 FROM \`$DB\`.nppes_providers WHERE entity_type != ''"
assert_query "practice states are mostly US states" "
    SELECT countIf(match(practice_state, '^[A-Z]{2}\$')) / count() > 0.99 FROM \`$DB\`.nppes_providers WHERE entity_type != ''"

# The reference tables belong to NPIs that exist.
for t in nppes_other_names nppes_practice_locations nppes_endpoints; do
    assert_query "every $t row belongs to an NPI in nppes_providers" "
        SELECT countIf(npi NOT IN (SELECT npi FROM \`$DB\`.nppes_providers)) = 0 FROM \`$DB\`.\`$t\`"
done

monitor_finish
