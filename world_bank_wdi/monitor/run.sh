#!/usr/bin/env bash
# runner: inline
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init

assert_min_rows world_bank_wdi 8000000
assert_min_rows world_bank_wdi_series 1400
assert_min_rows world_bank_wdi_countries 250
assert_min_rows world_bank_wdi_notes 500000

# The licence check, and the reason it is first. WDI is CC BY 4.0 except where a third party's
# terms apply, and the loader excludes any indicator whose License Type does not begin "CC BY" -
# today the six SIPRI military expenditure and arms transfer series. This asserts that what was
# excluded stayed excluded: a future release that renames the column, or a loader change that
# drops the filter, would otherwise republish data nobody granted us the right to republish.
assert_query "no observation belongs to an indicator we may not redistribute" "
    SELECT count() = 0 FROM \`$DB\`.world_bank_wdi
    WHERE indicator_code IN (
        SELECT indicator_code FROM \`$DB\`.world_bank_wdi_series
        WHERE NOT startsWith(upper(license_type), 'CC BY'))"
assert_query "the restricted indicators are still described, so the gap is explained" "
    SELECT count() > 0 FROM \`$DB\`.world_bank_wdi_series
    WHERE NOT startsWith(upper(license_type), 'CC BY')"
# And no note about them either. A note carries no values, but one that annotates an observation
# this table does not hold is a dangling reference, and "SIPRI estimate" against a country-year
# that is not here invites someone to go looking for it.
assert_query "no note belongs to an indicator we may not redistribute" "
    SELECT count() = 0 FROM \`$DB\`.world_bank_wdi_notes
    WHERE indicator_code IN (
        SELECT indicator_code FROM \`$DB\`.world_bank_wdi_series
        WHERE NOT startsWith(upper(license_type), 'CC BY'))"

# Referential integrity. Both directions matter: an observation whose indicator is not in the
# series table has no unit and no definition, and is unusable; a country code the countries table
# has never heard of means the two files came from different releases.
assert_query "every observation's indicator is described" "
    SELECT count() = 0 FROM \`$DB\`.world_bank_wdi
    WHERE indicator_code NOT IN (SELECT indicator_code FROM \`$DB\`.world_bank_wdi_series)"
assert_query "every observation's economy is described" "
    SELECT count() = 0 FROM \`$DB\`.world_bank_wdi
    WHERE country_code NOT IN (SELECT country_code FROM \`$DB\`.world_bank_wdi_countries)"

# The aggregate flag, checked from both ends, because every cross-country sum depends on it and
# it is derived rather than published. 'WLD' is the world and must be an aggregate; 'BEL' is
# Belgium and must not be. If the Region column ever stops being the discriminator these fail.
assert_query "the World is an aggregate and Belgium is not" "
    SELECT (SELECT is_aggregate FROM \`$DB\`.world_bank_wdi_countries WHERE country_code = 'WLD')
       AND NOT (SELECT is_aggregate FROM \`$DB\`.world_bank_wdi_countries WHERE country_code = 'BEL')"
assert_query "is_aggregate is exactly 'has no region'" "
    SELECT countIf(is_aggregate != (trim(region) = '')) = 0 FROM \`$DB\`.world_bank_wdi_countries"
assert_query "there are between 30 and 80 aggregates" "
    SELECT countIf(is_aggregate) BETWEEN 30 AND 80 FROM \`$DB\`.world_bank_wdi_countries"
assert_query "there are at least 190 real economies" "
    SELECT countIf(NOT is_aggregate) >= 190 FROM \`$DB\`.world_bank_wdi_countries"

# The aggregates are not independent of the countries, which is the whole point of the warning.
# World population must be within a few percent of the sum of the countries - not equal, because
# the Bank's aggregate includes economies too small to report separately, but close. Getting this
# badly wrong is what a mis-derived is_aggregate looks like in practice.
assert_query "world population agrees with the sum of the countries to within 2%" "
    WITH (SELECT value FROM \`$DB\`.world_bank_wdi
          WHERE indicator_code = 'SP.POP.TOTL' AND country_code = 'WLD' AND year = 2022) AS wld,
         (SELECT sum(w.value) FROM \`$DB\`.world_bank_wdi AS w
          INNER JOIN \`$DB\`.world_bank_wdi_countries AS c USING (country_code)
          WHERE w.indicator_code = 'SP.POP.TOTL' AND w.year = 2022 AND NOT c.is_aggregate) AS parts
    SELECT abs(wld - parts) / wld < 0.02"

# Shape of the panel. The source starts in 1960 and a year beyond next year means a header column
# was read as data.
assert_query "years are between 1960 and next year" "
    SELECT min(year) >= 1960 AND max(year) <= toYear(now()) + 1 FROM \`$DB\`.world_bank_wdi"
assert_query "the panel reaches at least the year before last" "
    SELECT max(year) >= toYear(now()) - 2 FROM \`$DB\`.world_bank_wdi"
assert_query "no observation is duplicated" "
    SELECT count() = uniqExact((indicator_code, country_code, year)) FROM \`$DB\`.world_bank_wdi"
assert_query "an indicator is described once" "
    SELECT count() = uniqExact(indicator_code) FROM \`$DB\`.world_bank_wdi_series"
assert_query "an economy is described once" "
    SELECT count() = uniqExact(country_code) FROM \`$DB\`.world_bank_wdi_countries"

# Values. There is no universal range - the column holds counts, ratios and current-dollar levels
# together - but NaN and infinity are not numbers the World Bank publishes, and finding one means
# a parse went wrong rather than that a country had an unusual year.
assert_query "every value is finite" "
    SELECT countIf(isNaN(value) OR NOT isFinite(value)) = 0 FROM \`$DB\`.world_bank_wdi"
# Percentage-of-population indicators are the one family with a definition-given range, and they
# are a good canary for a column that shifted: 0-100 by construction, with a tolerance because a
# few of them legitimately exceed 100 (gross enrolment ratios count repeating pupils).
assert_query "access-to-electricity is a percentage" "
    SELECT max(value) <= 100 AND min(value) >= 0 FROM \`$DB\`.world_bank_wdi
    WHERE indicator_code = 'EG.ELC.ACCS.ZS'"

# Three independent anchors on well-known numbers. These are wide bands - they catch a decimal
# point or a currency unit, not a revision - and they are the check that the unpivot paired the
# right value with the right year, which no structural assertion can see.
assert_query "US GDP per capita in 2022 is between 60k and 90k current USD" "
    SELECT value BETWEEN 60000 AND 90000 FROM \`$DB\`.world_bank_wdi
    WHERE indicator_code = 'NY.GDP.PCAP.CD' AND country_code = 'USA' AND year = 2022"
assert_query "China's 2022 population is between 1.3 and 1.5 billion" "
    SELECT value BETWEEN 1.3e9 AND 1.5e9 FROM \`$DB\`.world_bank_wdi
    WHERE indicator_code = 'SP.POP.TOTL' AND country_code = 'CHN' AND year = 2022"
assert_query "Japanese life expectancy in 2021 is between 80 and 90 years" "
    SELECT value BETWEEN 80 AND 90 FROM \`$DB\`.world_bank_wdi
    WHERE indicator_code = 'SP.DYN.LE00.IN' AND country_code = 'JPN' AND year = 2021"

# The notes table's three grains. Each scope has exactly the keys that grain has, and mixing them
# up would make a note look like it applied to a different country or year than it does.
assert_query "the notes table has exactly the three known scopes" "
    SELECT arraySort(groupUniqArray(scope)) = ['country_series', 'observation', 'series_time']
    FROM \`$DB\`.world_bank_wdi_notes"
assert_query "observation notes carry a country, an indicator and a year" "
    SELECT count() = 0 FROM \`$DB\`.world_bank_wdi_notes
    WHERE scope = 'observation' AND (country_code = '' OR indicator_code = '' OR year = 0)"
assert_query "country_series notes carry no year" "
    SELECT countIf(year != 0) = 0 FROM \`$DB\`.world_bank_wdi_notes WHERE scope = 'country_series'"
assert_query "series_time notes carry no country" "
    SELECT countIf(country_code != '') = 0 FROM \`$DB\`.world_bank_wdi_notes WHERE scope = 'series_time'"

monitor_finish
