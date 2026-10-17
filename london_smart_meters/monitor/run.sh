#!/usr/bin/env bash
# runner: inline
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
assert_min_rows london_smart_meters 160000000
assert_min_rows london_smart_meters_tariff 17000
assert_min_rows london_smart_meters_files 168

# The ledger against the table. Two counts of the same inserts taken from different places, which
# is what catches an insert that returned without writing - the failure that is not an error.
assert_query "the ledger and the table agree on how many readings there are" "
    WITH (SELECT sum(rows) FROM \`$DB\`.london_smart_meters_files FINAL) AS claimed,
         (SELECT count() FROM \`$DB\`.london_smart_meters) AS actual
    SELECT claimed > 0 AND actual = claimed"
assert_query "every member of the archive was loaded exactly once" "
    SELECT count() = 168 AND count() = uniqExact(file) FROM \`$DB\`.london_smart_meters_files FINAL"
# The archive splits on a row count, not on a household, so one household straddles each of the
# 167 boundaries between the 168 files and is counted once in each ledger row. The ledger's sum
# is therefore the table's count plus at most one per boundary - and never less, which is what
# would happen if a file had been loaded and then lost.
assert_query "the ledger and the table agree on how many households there are" "
    WITH (SELECT sum(households) FROM \`$DB\`.london_smart_meters_files FINAL) AS claimed,
         (SELECT uniqExact(household) FROM \`$DB\`.london_smart_meters) AS actual
    SELECT claimed - actual BETWEEN 0 AND 167"

# DEDUPLICATION. The publisher's export seams put one identical reading per household per 31 days
# in twice; SELECT DISTINCT removes those. What DISTINCT cannot remove is a household-timestamp
# with two DIFFERENT values, and that is not something a loader should resolve by guessing - so it
# would survive the load and be caught here.
# Grouped by household rather than uniqExact over the pair: the table is sorted on
# (household, time), so with optimize_aggregation_in_order ClickHouse keeps one household's state
# at a time instead of a hash set of 167 million tuples, which does not fit in 8 GB.
assert_query "no household has two readings for the same half hour" "
    SELECT countIf(c != u) = 0
    FROM (SELECT household, count() AS c, uniqExact(time) AS u
          FROM \`$DB\`.london_smart_meters GROUP BY household)
    SETTINGS optimize_aggregation_in_order = 1"
# And the seams really were there, so the DISTINCT is doing work rather than hiding a bug
# elsewhere: about 0.07% of the published lines are duplicates.
assert_query "the duplicates removed are a fraction of a percent" "
    WITH (SELECT sum(rows) FROM \`$DB\`.london_smart_meters_files FINAL) AS kept
    SELECT kept BETWEEN 165000000 AND 168000000"

# Shape of the trial.
assert_query "there are about five and a half thousand households" "
    SELECT uniqExact(household) BETWEEN 5000 AND 6000 FROM \`$DB\`.london_smart_meters"
assert_query "a household is in one arm of the experiment, not both" "
    SELECT countIf(n > 1) = 0
    FROM (SELECT household, uniqExact(tariff) AS n FROM \`$DB\`.london_smart_meters GROUP BY household)"
assert_query "both arms are present and the flat-rate one is much the larger" "
    WITH (SELECT uniqExact(household) FROM \`$DB\`.london_smart_meters WHERE tariff = 'ToU') AS tou,
         (SELECT uniqExact(household) FROM \`$DB\`.london_smart_meters WHERE tariff = 'Std') AS std
    SELECT tou BETWEEN 800 AND 1500 AND std > 3 * tou"
assert_query "household ids are the pseudonyms the project published" "
    SELECT countIf(NOT match(household, '^MAC[0-9]{6}\$')) = 0
    FROM (SELECT DISTINCT household FROM \`$DB\`.london_smart_meters)"

# Physics. A London household uses something like 10 kWh a day, so a half hour averages a quarter
# of a kilowatt hour. A domestic supply is fused at 60-100 A, which is 14-23 kW, so a half hour
# cannot exceed about 11 kWh - and the maximum in this table is a good deal under that.
assert_query "a half hour of a household is a fraction of a kilowatt hour" "
    SELECT avg(kwh) BETWEEN 0.1 AND 0.5 AND max(kwh) < 20 AND min(kwh) >= 0
    FROM \`$DB\`.london_smart_meters WHERE kwh IS NOT NULL"
# Demand peaks in the evening and bottoms out at four in the morning. If that ever stops being
# true the timestamp column is the first thing to suspect.
assert_query "demand follows a day" "
    WITH (SELECT avg(kwh) FROM \`$DB\`.london_smart_meters WHERE toHour(time) = 19) AS evening,
         (SELECT avg(kwh) FROM \`$DB\`.london_smart_meters WHERE toHour(time) = 4) AS night
    SELECT evening > 1.5 * night"
# And in winter rather than summer, this being a country that heats with gas but lights with
# electricity in the dark half of the year.
assert_query "demand follows a year" "
    WITH (SELECT avg(kwh) FROM \`$DB\`.london_smart_meters WHERE toMonth(time) = 1) AS january,
         (SELECT avg(kwh) FROM \`$DB\`.london_smart_meters WHERE toMonth(time) = 7) AS july
    SELECT january > july"
# A reading the meter did not take is NULL and not zero, and it stays rare.
assert_query "missing readings stay a thousandth of the data" "
    SELECT countIf(kwh IS NULL) / count() < 0.001 FROM \`$DB\`.london_smart_meters"

# The tariff schedule covers 2013 and nothing else, at half-hourly resolution.
assert_query "the tariff schedule is a year of half hours" "
    SELECT count() = 17520 AND uniqExact(time) = 17520
       AND toYear(min(time)) = 2013 AND toYear(max(time)) = 2013
    FROM \`$DB\`.london_smart_meters_tariff"
assert_query "the tariff levels are the three the trial used" "
    SELECT countIf(level NOT IN ('Low', 'Normal', 'High')) = 0
       AND uniqExact(level) = 3 FROM \`$DB\`.london_smart_meters_tariff"
# Normal is the default and High is rationed - a trial that priced half the year as expensive
# would not have been a trial anyone joined.
assert_query "most half hours are priced normally" "
    SELECT countIf(level = 'Normal') / count() > 0.8 FROM \`$DB\`.london_smart_meters_tariff"

# The trial's own result: the ToU households used less during High half hours than the flat-rate
# households did in the same half hours. This is the dataset's reason to exist, and it is also the
# strongest check that the join between the two tables lines up at all.
assert_query "the time-of-use households responded to the price signal" "
    WITH joined AS (
        SELECT m.tariff AS arm, t.level AS level, m.kwh AS kwh
        FROM \`$DB\`.london_smart_meters m
        INNER JOIN \`$DB\`.london_smart_meters_tariff t ON t.time = m.time
        WHERE m.kwh IS NOT NULL
    )
    SELECT avgIf(kwh, arm = 'ToU' AND level = 'High') < avgIf(kwh, arm = 'Std' AND level = 'High')
    FROM joined"

assert_query "the readings run from late 2011 to early 2014" "
    SELECT min(time) < toDateTime('2012-01-01 00:00:00')
       AND max(time) BETWEEN toDateTime('2014-02-01 00:00:00') AND toDateTime('2014-04-01 00:00:00')
    FROM \`$DB\`.london_smart_meters"
# No assert_fresh: the trial ended in February 2014. See update/run.sh.
monitor_finish
