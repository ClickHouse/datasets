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
# The scope column, which is the one thing standing between a reader and a triple-counted sum.
assert_query "scopes are the three levels EIA mixes together" "
    SELECT countIf(scope NOT IN ('ba', 'region', 'country')) = 0 FROM \`$DB\`.eia930"
assert_query "US48 is the only country-level code, and there are thirteen regions" "
    SELECT (SELECT uniqExact(ba) FROM \`$DB\`.eia930 WHERE scope = 'country') = 1
       AND (SELECT uniqExact(ba) FROM \`$DB\`.eia930 WHERE scope = 'region') = 13"
# The aggregates have to agree with what they aggregate, or the scope labels are on the wrong
# rows. US48 generation should be close to the sum of the real balancing authorities - not exact,
# because a handful of BAs sit outside the Lower 48 and because EIA computes them separately.
assert_query "the country total matches the sum of the balancing authorities" "
    WITH (SELECT sum(value) FROM \`$DB\`.eia930
          WHERE scope = 'country' AND measure = 'NG' AND fuel = '' AND toYear(time) = 2024) AS total,
         (SELECT sum(value) FROM \`$DB\`.eia930
          WHERE scope = 'ba' AND measure = 'NG' AND fuel = '' AND toYear(time) = 2024) AS parts
    SELECT abs(total - parts) / total < 0.1"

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
                                'CON', 'IMPR', 'EXPR', 'GER', 'CER')) = 0
    FROM \`$DB\`.eia930"
# The CO2 series carry their own vocabulary in the fuel column and three of its members - CON,
# IMPR, EXPR - are totals of the others. This is the check that notices if a new one appears,
# because a new total added to a sum is a silent doubling.
assert_query "the emissions vocabulary is the one documented" "
    SELECT countIf(fuel NOT IN ('COL', 'NG', 'OIL', 'OTH', 'CON', 'IMPR', 'EXPR', 'GER', 'CER')) = 0
    FROM \`$DB\`.eia930 WHERE measure = 'CO2'"
# CER and GER are an intensity in tonnes per MWh, not tonnes, however EIA labels them. If they
# ever arrive in the millions they have become something else and every CO2 sum that does not
# exclude them is wrong.
assert_query "the emissions-intensity series are an intensity" "
    SELECT max(value) < 5 FROM \`$DB\`.eia930 WHERE measure = 'CO2' AND fuel IN ('CER', 'GER')"
# Emissions generated is CON + EXPR - IMPR, and divided by generation it has to come out as a
# carbon intensity: a fossil-heavy grid is 0.5-0.7 t/MWh, a hydro one near zero, and the national
# average is a third of a tonne. This is the check that would catch the arithmetic being wrong in
# either direction - the per-fuel series instead of the trade terms gives 0.014.
assert_query "the national carbon intensity is a third of a tonne per MWh" "
    WITH (SELECT sumIf(value, fuel = 'CON') + sumIf(value, fuel = 'EXPR') - sumIf(value, fuel = 'IMPR')
          FROM \`$DB\`.eia930
          WHERE scope = 'ba' AND measure = 'CO2' AND toYear(time) = 2025) AS co2,
         (SELECT sum(value) FROM \`$DB\`.eia930
          WHERE scope = 'ba' AND measure = 'NG' AND fuel = '' AND subregion = ''
            AND toYear(time) = 2025) AS gen
    SELECT co2 / gen BETWEEN 0.2 AND 0.6"
assert_query "every balancing authority code is short and upper case" "
    SELECT countIf(NOT match(ba, '^[A-Z0-9]{2,8}\$')) = 0 FROM \`$DB\`.eia930_series"

# Physics and arithmetic. These are the checks that would notice a unit change or a column shift,
# and they are stated as ratios rather than absolutes so that the grid is allowed to grow.
assert_query "the big balancing authorities are all present" "
    SELECT countIf(ba IN ('CISO', 'PJM', 'MISO', 'ERCO', 'SWPP', 'NYIS', 'ISNE', 'BPAT')) = 8
    FROM (SELECT DISTINCT ba FROM \`$DB\`.eia930)"
# PJM is the largest balancing authority in the US and its demand runs 60-165 GW; the median is
# 89,720 MW and the 99th percentile 138,617.
#
# The MEDIAN, not the mean. Three of PJM's 68,190 hours carry impossible values, one of them
# 2,147,480,000 - which is Int32 saturation, upstream - and that single row drags the mean to
# 152,688 MW, half again the true figure. Asserting on a mean in a column known to contain a
# saturation sentinel is a check that fails for the one reason it should tolerate.
assert_query "PJM's median demand is tens of gigawatts" "
    SELECT median(value) BETWEEN 60000 AND 120000
    FROM \`$DB\`.eia930 WHERE ba = 'PJM' AND measure = 'D' AND subregion = '' AND value IS NOT NULL"
# US natural gas generation was about 1,850 TWh in 2024. Summing the balancing authorities should
# land near that; summing everything regardless of scope gives 5,065, which is what this catches.
assert_query "a scoped sum of gas generation is the right order of magnitude" "
    SELECT sum(value) / 1e6 BETWEEN 1000 AND 2500
    FROM \`$DB\`.eia930
    WHERE scope = 'ba' AND measure = 'NG' AND fuel = 'NG' AND toYear(time) = 2024 AND value IS NOT NULL"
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
