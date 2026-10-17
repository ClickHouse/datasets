#!/usr/bin/env bash
# runner: inline
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
assert_min_rows eia930 70000000
assert_min_rows eia930_series 1400

# The series table states how many points EIA put in the file for each series; the fact table says
# how many rows came out. They are two counts of the same thing taken from different places in the
# same parse, which is weaker than this collection's usual three-way check - there is no second
# source here - but it is what catches a WHERE clause that quietly dropped a shape of series.
assert_query "the rows match the point counts the file states" "
    WITH (SELECT sum(points) FROM \`$DB\`.eia930_series) AS claimed,
         (SELECT count() FROM \`$DB\`.eia930) AS actual
    SELECT abs(actual - claimed) / claimed < 0.001"
assert_query "a series appears once" "
    SELECT count() = uniqExact(series_id) FROM \`$DB\`.eia930_series"

# UTC only. The local-time twin of every series is deliberately not loaded, and the way that would
# break is for the filter to stop working and the table to double - which would show up here
# before anybody noticed their sums were twice what they should be.
assert_query "no local-time series was loaded" "
    SELECT countIf(series_id LIKE '%.HL') = 0 FROM \`$DB\`.eia930_series"
assert_query "an hour of one series appears once" "
    SELECT count() = uniqExact((time, ba, measure, fuel, subregion, counterparty))
    FROM \`$DB\`.eia930 WHERE ba = 'CISO'"

# The decomposition of the series id. Each measure uses the second field differently, and these
# are the assertions that would catch it being read into the wrong column.
assert_query "measures are the six EIA-930 publishes" "
    SELECT countIf(measure NOT IN ('D', 'DF', 'NG', 'TI', 'ID', 'CO2')) = 0 FROM \`$DB\`.eia930"
assert_query "only interchange rows have a counterparty" "
    SELECT countIf(counterparty != '' AND measure != 'ID') = 0
       AND countIf(counterparty = '' AND measure = 'ID') = 0
    FROM \`$DB\`.eia930"
assert_query "only generation and emissions rows have a fuel" "
    SELECT countIf(fuel != '' AND measure NOT IN ('NG', 'CO2')) = 0 FROM \`$DB\`.eia930"
assert_query "fuels are the codes EIA uses" "
    SELECT countIf(fuel NOT IN ('', 'COL', 'NG', 'NUC', 'OIL', 'SUN', 'WND', 'WAT', 'OTH', 'UNK',
                                'EM', 'CON', 'IMPR', 'EXPR', 'GER', 'CER')) = 0
    FROM \`$DB\`.eia930"
assert_query "every balancing authority code is short and upper case" "
    SELECT countIf(NOT match(ba, '^[A-Z0-9]{2,8}\$')) = 0 FROM \`$DB\`.eia930_series"

# Physics and arithmetic. These are the checks that would notice a unit change or a column shift,
# and they are stated as ratios rather than absolutes so that the grid is allowed to grow.
assert_query "the big balancing authorities are all present" "
    SELECT countIf(ba IN ('CISO', 'PJM', 'MISO', 'ERCO', 'SWPP', 'NYIS', 'ISNE', 'BPAT')) = 8
    FROM (SELECT DISTINCT ba FROM \`$DB\`.eia930)"
# PJM is the largest balancing authority in the US and its demand runs 60-165 GW. A mean outside
# a very wide band around that means the units moved or the wrong rows were summed.
assert_query "PJM's mean demand is tens of gigawatts" "
    SELECT avg(value) BETWEEN 50000 AND 150000
    FROM \`$DB\`.eia930 WHERE ba = 'PJM' AND measure = 'D' AND subregion = '' AND value IS NOT NULL"
# Solar is zero at night and is not at noon. If this ever stopped being true the fuel column would
# be the first thing to suspect.
assert_query "solar generation follows the sun" "
    WITH (SELECT avg(value) FROM \`$DB\`.eia930
          WHERE ba = 'CISO' AND measure = 'NG' AND fuel = 'SUN' AND toHour(time) = 20) AS midday,
         (SELECT avg(value) FROM \`$DB\`.eia930
          WHERE ba = 'CISO' AND measure = 'NG' AND fuel = 'SUN' AND toHour(time) = 8) AS midnight
    SELECT midday > 1000 AND midnight < 100"
# A gap is published as an empty string and stored as NULL; it should stay a small minority. A
# jump here means EIA stopped reporting or the parse started reading the wrong field.
assert_query "most hours have a value" "
    SELECT countIf(value IS NULL) / count() < 0.05 FROM \`$DB\`.eia930"
# Nine values across four series exceed a hundred million, which is thousands of times the entire
# US grid - upstream glitches, kept as published. A handful is the source being itself; hundreds
# would be a parse reading the wrong column.
assert_query "impossible values stay a handful" "
    SELECT countIf(abs(value) > 100000000) < 100 FROM \`$DB\`.eia930"

assert_query "the history starts in 2015 and reaches this week" "
    SELECT min(time) >= toDateTime('2015-01-01 00:00:00')
       AND max(time) >= now() - INTERVAL 10 DAY
    FROM \`$DB\`.eia930"
assert_fresh eia930 time '10 DAY'
monitor_finish
