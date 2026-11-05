#!/usr/bin/env bash
# runner: inline
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init

assert_min_rows uk_postcodes 2500000

assert_query "a postcode appears once" "
    SELECT count() = uniqExact(postcode) FROM \`$DB\`.uk_postcodes"
assert_query "every row comes from one release" "
    SELECT uniqExact(\`release\`) = 1 FROM \`$DB\`.uk_postcodes"

# The join key. uk_price_paid stores the outward and inward parts separately, and the whole
# point of this table is to join them back together: concat(postcode1, ' ', postcode2) has to
# equal `postcode` exactly. One space, always, is what makes that true.
assert_query "every postcode has exactly one space" "
    SELECT countIf(length(postcode) - length(replaceAll(postcode, ' ', '')) != 1) = 0
    FROM \`$DB\`.uk_postcodes"
assert_query "postcodes are 6 to 8 characters" "
    SELECT min(length(postcode)) >= 6 AND max(length(postcode)) <= 8 FROM \`$DB\`.uk_postcodes"
# Almost all, not all: GIR 0AA (Girobank) and a few Northern Irish and overseas forms do not fit
# the standard pattern and are real postcodes.
assert_query "almost every postcode has the standard shape" "
    SELECT countIf(match(postcode, '^[A-Z]{1,2}[0-9][A-Z0-9]? [0-9][A-Z]{2}\$')) / count() > 0.999
    FROM \`$DB\`.uk_postcodes"

# COORDINATES. The source writes latitude 99.999999 for a postcode with no grid reference, which
# is a real place near the North Pole as far as any map is concerned. They must be NULL, and
# everything that is not NULL must be inside the UK's bounding box - which is the check that
# would catch the sentinel coming back, or a latitude/longitude swap.
assert_query "every coordinate that exists is inside the UK" "
    SELECT countIf(latitude < 49 OR latitude > 61 OR longitude < -9 OR longitude > 2) = 0
    FROM \`$DB\`.uk_postcodes WHERE latitude IS NOT NULL"
assert_query "the no-grid-reference sentinel became NULL" "
    SELECT countIf(latitude > 90) = 0 FROM \`$DB\`.uk_postcodes WHERE latitude IS NOT NULL"
# A postcode with no location is exactly a postcode the source flagged as having no grid
# reference. If these two ever disagreed, either the sentinel changed or the flag stopped
# meaning what it means.
assert_query "missing coordinates are exactly the grid_quality 9 rows" "
    SELECT countIf((latitude IS NULL) != (grid_quality = 9)) = 0 FROM \`$DB\`.uk_postcodes"
assert_query "between 0.1% and 5% of postcodes have no location" "
    SELECT countIf(latitude IS NULL) / count() BETWEEN 0.001 AND 0.05 FROM \`$DB\`.uk_postcodes"

# TERMINATED POSTCODES, which are a third of the table and must stay that way. If `terminated`
# ever became all-NULL, every query that filters on it would silently start returning the whole
# history as current.
assert_query "a third of postcodes are terminated" "
    SELECT countIf(terminated IS NOT NULL) / count() BETWEEN 0.1 AND 0.6 FROM \`$DB\`.uk_postcodes"
assert_query "a terminated postcode was introduced before it was terminated" "
    SELECT countIf(terminated < introduced) = 0 FROM \`$DB\`.uk_postcodes WHERE terminated IS NOT NULL"
# The postcode system was rolled out through the 1960s and completed in 1974, and ONSPD carries
# introduction dates from 1973-08 onward. 1970 is the floor, not 1980.
assert_query "introduction dates are between 1970 and today" "
    SELECT min(introduced) >= toDate('1970-01-01') AND max(introduced) <= today()
    FROM \`$DB\`.uk_postcodes WHERE introduced > toDate('1970-01-01')"

# The geographies that make the table worth joining to. These are codes, so the check is that
# they are populated and shaped like ONS codes (one letter, eight digits) rather than empty.
# local_authority_code is empty for 11,092 postcodes - the Channel Islands and the Isle of Man,
# which are Crown Dependencies with no UK local authority. country_code is never empty, and
# lsoa_2021 covers all but 0.4%.
assert_query "the required geographies are populated" "
    SELECT countIf(country_code = '') = 0
       AND countIf(local_authority_code = '') / count() < 0.01
       AND countIf(lsoa_2021 = '') / count() < 0.2
    FROM \`$DB\`.uk_postcodes"
# Six, not four. ONSPD covers the four UK nations (E92, N92, S92, W92) and also the Channel
# Islands (L93) and the Isle of Man (M83), which are Crown Dependencies rather than part of the
# UK but have British postcodes and appear here.
assert_query "country codes are the four nations plus the two Crown Dependencies" "
    SELECT arraySort((SELECT groupUniqArray(country_code) FROM \`$DB\`.uk_postcodes WHERE country_code != ''))
         = ['E92000001', 'L93000001', 'M83000003', 'N92000002', 'S92000003', 'W92000004']"
assert_query "local authority codes look like ONS codes" "
    SELECT countIf(NOT match(local_authority_code, '^[A-Z][0-9]{8}\$')) / count() < 0.01
    FROM \`$DB\`.uk_postcodes WHERE local_authority_code != ''"
assert_query "there are between 300 and 500 local authorities" "
    SELECT uniqExactIf(local_authority_code, NOT endsWith(local_authority_code, '99999999'))
           BETWEEN 300 AND 500
    FROM \`$DB\`.uk_postcodes"

# Anchors. Two postcodes that are not going to move, one of them the most famous in the country.
assert_query "Downing Street is in Westminster, where it should be" "
    SELECT abs(latitude - 51.50) < 0.05 AND abs(longitude - (-0.127)) < 0.05
       AND country_code = 'E92000001'
    FROM \`$DB\`.uk_postcodes WHERE postcode = 'SW1A 2AA'"
assert_query "EH1 postcodes are in Scotland" "
    SELECT countIf(country_code != 'S92000003') = 0
    FROM \`$DB\`.uk_postcodes WHERE startsWith(postcode, 'EH1 ')"

monitor_finish
