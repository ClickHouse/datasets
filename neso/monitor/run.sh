#!/usr/bin/env bash
# runner: inline
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
assert_min_rows neso_demand 5000000
assert_min_rows neso_generation_mix 3000000
assert_min_rows neso_loaded 20

# The ledger against the tables: two independent counts of the same inserts.
assert_query "the ledger and the demand table agree on how many rows there are" "
    WITH (SELECT sum(rows) FROM \`$DB\`.neso_loaded FINAL WHERE resource = 'demand') AS claimed,
         (SELECT count() FROM \`$DB\`.neso_demand) AS actual
    SELECT claimed > 0 AND actual = claimed"
assert_query "a year was loaded once" "
    SELECT count() = uniqExact((resource, year)) FROM \`$DB\`.neso_loaded FINAL"

# Settlement periods and the clocks. A settlement day is the local day, so it has 46 periods on
# the morning the clocks go forward and 50 on the morning they go back. Both of those have to be
# in here, and nothing else may be: a year of plain 48s would mean the source had changed, and a
# day with 49 or 47 would mean the arithmetic had.
assert_query "a settlement day has 48 periods, or 46 and 50 at the clock changes" "
    SELECT countIf(n NOT IN (46, 48, 50)) = 0
    FROM (SELECT settlement_date, uniqExact(settlement_period) AS n
          FROM \`$DB\`.neso_demand WHERE series = 'ND' GROUP BY settlement_date)"
assert_query "every year has exactly one short day and one long one" "
    SELECT countIf(short != 1 OR long != 1) = 0
    FROM (SELECT toYear(settlement_date) AS y,
                 countIf(n = 46) AS short, countIf(n = 50) AS long
          FROM (SELECT settlement_date, uniqExact(settlement_period) AS n
                FROM \`$DB\`.neso_demand
                WHERE series = 'ND'
                  AND toYear(settlement_date) > 2001
                  AND toYear(settlement_date) < toYear(today())
                GROUP BY settlement_date)
          GROUP BY y)"
# And the timestamps that come out of them are half an hour apart with no gaps and no repeats,
# which is the check that the local-to-UTC arithmetic is right on exactly those two days.
assert_query "the timestamps are half-hourly with no repeats" "
    SELECT count() = uniqExact(time) FROM \`$DB\`.neso_demand WHERE series = 'ND'"
assert_query "the long day really is an hour longer than the short one" "
    WITH (SELECT max(time) - min(time) FROM \`$DB\`.neso_demand
          WHERE series = 'ND' AND settlement_date = toDate('2024-10-27')) AS long,
         (SELECT max(time) - min(time) FROM \`$DB\`.neso_demand
          WHERE series = 'ND' AND settlement_date = toDate('2024-03-31')) AS short
    SELECT long - short = 2 * 3600"

# The series vocabulary. A column the loader does not know fails the load; this is the other half
# of that check, asserting the ones that should be here are.
# NESO's current-year file is a live feed: it carries settlement periods it has not metered yet,
# flagged F, and replaces them with the outturn later. They are kept and labelled rather than
# dropped, because a demand series that silently ended three weeks ago is worse than one that
# says which of its last rows are still estimates - but everything older than the current year
# must be an outturn, or the flag has been read from the wrong column.
assert_query "only the current year contains forecasts" "
    SELECT countIf(is_forecast = 1 AND toYear(time) < toYear(today())) = 0 FROM \`$DB\`.neso_demand"
assert_query "most of the current year has been metered" "
    SELECT countIf(is_forecast = 1) / count() < 0.2
    FROM \`$DB\`.neso_demand WHERE toYear(time) = toYear(today())"

assert_query "the demand series are the ones the source publishes" "
    SELECT countIf(series NOT IN (
        'ND','TSD','ENGLAND_WALES_DEMAND','EMBEDDED_WIND_GENERATION','EMBEDDED_WIND_CAPACITY',
        'EMBEDDED_SOLAR_GENERATION','EMBEDDED_SOLAR_CAPACITY','NON_BM_STOR','PUMP_STORAGE_PUMPING',
        'SCOTTISH_TRANSFER','IFA_FLOW','IFA2_FLOW','BRITNED_FLOW','MOYLE_FLOW','EAST_WEST_FLOW',
        'NEMO_FLOW','NSL_FLOW','ELECLINK_FLOW','VIKING_FLOW','GREENLINK_FLOW')) = 0
    FROM (SELECT DISTINCT series FROM \`$DB\`.neso_demand)"
# The interconnectors arrived one at a time and the data shows it - but as ZEROS, not as absence.
# Once NESO adds a cable's column it backfills every earlier settlement period of that file with
# 0, so the first row is the year the column appeared and the first non-zero row is roughly the
# year the cable was energised. Both are worth asserting: the second is the physics, and the
# first is the file format.
assert_query "a cable carries nothing until it is built" "
    SELECT toYear(min(time)) >= 2023
    FROM \`$DB\`.neso_demand WHERE series = 'VIKING_FLOW' AND value != 0"
assert_query "the newest cable is newer than the one before it" "
    WITH (SELECT toYear(min(time)) FROM \`$DB\`.neso_demand WHERE series = 'GREENLINK_FLOW' AND value != 0) AS greenlink,
         (SELECT toYear(min(time)) FROM \`$DB\`.neso_demand WHERE series = 'NSL_FLOW' AND value != 0) AS nsl
    SELECT greenlink > nsl AND greenlink >= 2024"
assert_query "the oldest interconnector is there from the start" "
    SELECT toYear(min(time)) <= 2002 FROM \`$DB\`.neso_demand WHERE series = 'IFA_FLOW'"

# Physics. GB national demand runs 17-55 GW; it peaked around 2005 and has fallen by a third.
assert_query "national demand is tens of gigawatts" "
    SELECT median(value) BETWEEN 25000 AND 40000 AND max(value) < 70000 AND min(value) > 10000
    FROM \`$DB\`.neso_demand WHERE series = 'ND' AND is_forecast = 0"
assert_query "demand has fallen since the middle of the 2000s" "
    WITH (SELECT avg(value) FROM \`$DB\`.neso_demand WHERE series = 'ND' AND toYear(time) = 2005) AS then,
         (SELECT avg(value) FROM \`$DB\`.neso_demand WHERE series = 'ND' AND toYear(time) = 2024) AS now
    SELECT now < 0.8 * then"
# Embedded solar is gigawatts at midday and all but zero at night - all but, because it is an
# estimate rather than a measurement and the model emits the odd megawatt in the small hours: 105
# of the 12,954 half hours at 01:00 are non-zero, the largest of them 11 MW, against a mean of
# 0.02. This is also the check that `time` is UTC rather than a wall clock read as one.
assert_query "embedded solar follows the sun" "
    WITH (SELECT avg(value) FROM \`$DB\`.neso_demand
          WHERE series = 'EMBEDDED_SOLAR_GENERATION' AND toHour(time) = 12 AND toMonth(time) = 6) AS noon,
         (SELECT avg(value) FROM \`$DB\`.neso_demand
          WHERE series = 'EMBEDDED_SOLAR_GENERATION' AND toHour(time) = 1) AS night
    SELECT noon > 3000 AND night < 1"
assert_query "embedded generation never exceeds its own registered capacity by much" "
    WITH g AS (SELECT time, value AS gen FROM \`$DB\`.neso_demand WHERE series = 'EMBEDDED_SOLAR_GENERATION'),
         c AS (SELECT time, value AS cap FROM \`$DB\`.neso_demand WHERE series = 'EMBEDDED_SOLAR_CAPACITY')
    SELECT countIf(gen > cap * 1.1) / count() < 0.001 FROM g INNER JOIN c ON g.time = c.time"

# The generation mix, and the three kinds the source mixes into one column.
assert_query "the generation-mix kinds are fuel, total and intensity" "
    SELECT countIf(kind NOT IN ('fuel', 'total', 'intensity')) = 0 FROM \`$DB\`.neso_generation_mix"
# GENERATION is the sum of all eleven fuels including WIND_EMB - measured over 2024 it agrees to
# the last published decimal - which is exactly why `kind` has to exist: summing this column
# without it doubles the grid and then adds the four other aggregates on top.
assert_query "the source's own total really is the total of its fuels" "
    WITH (SELECT sum(value) FROM \`$DB\`.neso_generation_mix
          WHERE kind = 'total' AND series = 'GENERATION' AND toYear(time) = 2024) AS total,
         (SELECT sum(value) FROM \`$DB\`.neso_generation_mix
          WHERE kind = 'fuel' AND toYear(time) = 2024) AS parts
    SELECT abs(total - parts) / total < 0.001"
assert_query "carbon intensity is grams per kilowatt hour and has fallen a long way" "
    WITH (SELECT avg(value) FROM \`$DB\`.neso_generation_mix
          WHERE series = 'CARBON_INTENSITY' AND toYear(time) = 2012) AS then,
         (SELECT avg(value) FROM \`$DB\`.neso_generation_mix
          WHERE series = 'CARBON_INTENSITY' AND toYear(time) = 2024) AS now
    SELECT then BETWEEN 400 AND 600 AND now BETWEEN 50 AND 200 AND now < then / 2"
# Coal averaged 15.6 GW in 2012 - nearly half the grid - and the last station closed in September
# 2024. It does not go to exactly zero afterwards: a residual of a hundred-odd megawatts shows up
# occasionally, so the test is that the peak since 2025 is smaller than 2012'"'"'s average by two
# orders of magnitude, not that the column is empty.
assert_query "coal went from half the grid to a rounding error" "
    WITH (SELECT avg(value) FROM \`$DB\`.neso_generation_mix
          WHERE series = 'COAL' AND toYear(time) = 2012) AS then,
         (SELECT max(value) FROM \`$DB\`.neso_generation_mix
          WHERE series = 'COAL' AND time >= toDateTime('2025-01-01 00:00:00')) AS now
    SELECT then > 8000 AND now < then / 100"
assert_query "no generation-mix series was dropped" "
    SELECT uniqExact(series) = 17 FROM \`$DB\`.neso_generation_mix"

# NESO settles before it publishes: the demand file was three weeks behind when this was written
# (data to 2026-09-25 on 2026-10-17), so the freshness window is six weeks rather than a week.
# The generation mix is close to live.
assert_query "the demand history starts in 2001 and reaches the last month or so" "
    SELECT min(time) < toDateTime('2002-01-01 00:00:00')
       AND max(time) >= now() - INTERVAL 42 DAY
    FROM \`$DB\`.neso_demand"
assert_fresh neso_demand time '42 DAY'
# 21 days, not 7. The resource is rewritten daily - its last_modified was 16:15 today - but
# the data inside it runs about ten days behind: on 2026-11-14 the CSV ended at 2026-11-04
# 23:30. Seven days asserted a lag NESO does not keep to.
assert_fresh neso_generation_mix time '21 DAY'
monitor_finish
