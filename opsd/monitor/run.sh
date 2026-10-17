#!/usr/bin/env bash
# runner: inline
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
assert_min_rows opsd 13000000
assert_min_rows opsd_columns 250

# Two counts of the same thing from different places in the parse: the column table records how
# many non-null hours each column contributed, the fact table holds the rows. There is no second
# source to check against - the file is one frozen CSV - so this is what catches a column that
# was decomposed into the wrong (country, zone, variable) and merged with another.
assert_query "the rows match the per-column counts" "
    WITH (SELECT sum(points) FROM \`$DB\`.opsd_columns) AS claimed,
         (SELECT count() FROM \`$DB\`.opsd) AS actual
    SELECT actual = claimed"
assert_query "every column decomposed to a distinct triple" "
    SELECT count() = uniqExact((country, zone, variable)) FROM \`$DB\`.opsd_columns"
assert_query "an hour of one series appears once" "
    SELECT count() = uniqExact((time, country, zone, variable)) FROM \`$DB\`.opsd"

# The vocabulary. A column matching no known variable fails the load outright, so these assert the
# other direction: that nothing was decomposed into a variable or a country that does not exist.
assert_query "variables are the fifteen OPSD publishes" "
    SELECT countIf(variable NOT IN (
        'load_actual_entsoe_transparency', 'load_forecast_entsoe_transparency', 'price_day_ahead',
        'solar_generation_actual', 'solar_capacity', 'solar_profile',
        'wind_generation_actual', 'wind_capacity', 'wind_profile',
        'wind_onshore_generation_actual', 'wind_onshore_capacity', 'wind_onshore_profile',
        'wind_offshore_generation_actual', 'wind_offshore_capacity', 'wind_offshore_profile')) = 0
    FROM \`$DB\`.opsd"
assert_query "countries are two-letter codes" "
    SELECT countIf(NOT match(country, '^[A-Z]{2}\$')) = 0 FROM \`$DB\`.opsd"
assert_query "the four German TSOs are all present as zones" "
    SELECT countIf(zone IN ('50hertz', 'amprion', 'tennet', 'transnetbw')) = 4
    FROM (SELECT DISTINCT zone FROM \`$DB\`.opsd WHERE country = 'DE')"

# Physics. Load is positive and in megawatts; a profile is a fraction; a price can be negative,
# which is the interesting part of European power markets and must not be clipped away.
# Positive, in megawatts, and almost never impossible. Exactly one value of 2,791,562 exceeds
# 200 GW: Slovakia reports 2,170,811 MW for the hour of 2020-02-01T20:00, against a mean of 3,337
# - five times the entire European grid, for one hour, in one country. It is upstream and it is
# kept. The mean is the real check here; a unit change would move that rather than the tail.
assert_query "load is positive and in megawatts" "
    SELECT min(value) > 0
       AND countIf(value > 200000) < 10
       AND avg(value) BETWEEN 1000 AND 50000
    FROM \`$DB\`.opsd WHERE variable = 'load_actual_entsoe_transparency'"
assert_query "generation is never negative" "
    SELECT min(value) >= 0 FROM \`$DB\`.opsd WHERE variable LIKE '%generation_actual'"
# A profile is generation over registered capacity, and 2.288% of them exceed 1.0 - up to 1.498.
# That is not an error: a capacity register lags the installations it counts, so a fleet that grew
# this quarter generates more than last quarter's denominator says it can. Above about 1.6 would
# mean the denominator was wrong rather than stale.
assert_query "profiles are fractions, allowing for a capacity register that lags" "
    SELECT min(value) >= 0 AND max(value) < 1.6 AND countIf(value > 1) / count() < 0.1
    FROM \`$DB\`.opsd WHERE variable LIKE '%_profile'"
# Negative prices are real - a surplus of wind with nothing to absorb it - and Germany has had
# hundreds of such hours. A table with none of them would mean they had been filtered or clipped.
assert_query "negative day-ahead prices survive" "
    SELECT countIf(value < 0) > 100 FROM \`$DB\`.opsd WHERE variable = 'price_day_ahead'"
assert_query "German load is tens of gigawatts" "
    SELECT avg(value) BETWEEN 30000 AND 80000
    FROM \`$DB\`.opsd WHERE country = 'DE' AND zone = '' AND variable = 'load_actual_entsoe_transparency'"
# Solar at local midnight is zero and at local midday is not. Europe is UTC+1/+2, so 12:00 UTC is
# the middle of the day everywhere in the set.
assert_query "solar generation follows the sun" "
    WITH (SELECT avg(value) FROM \`$DB\`.opsd WHERE country = 'DE' AND zone = ''
          AND variable = 'solar_generation_actual' AND toHour(time) = 12) AS midday,
         (SELECT avg(value) FROM \`$DB\`.opsd WHERE country = 'DE' AND zone = ''
          AND variable = 'solar_generation_actual' AND toHour(time) = 0) AS midnight
    SELECT midday > 5000 AND midnight < 10"

# The dataset is frozen, so these are exact rather than approximate - and if OPSD ever does
# publish again, this is what will notice.
assert_query "the series runs from 2014-12-31 to 2020-09-30" "
    SELECT min(time) = toDateTime('2014-12-31 23:00:00')
       AND max(time) >= toDateTime('2020-09-30 23:00:00')
    FROM \`$DB\`.opsd"
# Deliberately NOT assert_fresh. The newest package is 2020-10-06 and there will not be another;
# a freshness check here would page nightly about a research project that ended.
monitor_finish
