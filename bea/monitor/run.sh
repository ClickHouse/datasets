#!/usr/bin/env bash
# runner: inline
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init

assert_min_rows bea_observations 3400000
assert_min_rows bea_series 10000
assert_min_rows bea_tables 300
assert_min_rows bea_table_lines 15000

# The thousands separators, which are the one way to get this source quietly wrong. BEA writes
# "105,322" rather than 105322, and a float conversion that leaves the comma returns NULL for
# every value above a thousand - that is, for most of the national accounts, leaving a table that
# is right wherever the economy was small. Two checks: nothing is missing, and the big numbers
# really are big.
assert_query "every value parsed" "
    SELECT count() = 0 FROM \`$DB\`.bea_observations WHERE isNaN(value)"
assert_query "the large values survived the thousands separators" "
    SELECT count() > 100000 FROM \`$DB\`.bea_observations WHERE abs(value) > 1000"
assert_query "nominal GDP in 2024 is 29.4 trillion dollars" "
    SELECT round(value / 1000000, 1) = 29.4 FROM \`$DB\`.bea_observations
    WHERE series = 'A191RC' AND freq = 'A' AND period = '2024'"
assert_query "nominal GDP in 1929 is 104.6 billion dollars" "
    SELECT round(value / 1000, 1) = 104.6 FROM \`$DB\`.bea_observations
    WHERE series = 'A191RC' AND freq = 'A' AND period = '1929'"
# Real GDP is in chained 2017 dollars, so it is *larger* than nominal before 2017 and smaller
# after, and the two cross exactly at the base year. That is a sharper test of the two series
# being what they claim than any single value.
assert_query "real and nominal GDP cross at the 2017 base year" "
    SELECT countIf(toYear(x.date) < 2017 AND x.value <= n.value) = 0
       AND countIf(toYear(x.date) > 2017 AND x.value >= n.value) = 0
       AND countIf(toYear(x.date) = 2017 AND round(x.value) != round(n.value)) = 0
    FROM \`$DB\`.bea_observations AS x
    INNER JOIN \`$DB\`.bea_observations AS n
        ON n.series = 'A191RC' AND n.freq = x.freq AND n.period = x.period
    WHERE x.series = 'A191RX' AND x.freq = 'A'"

# The three frequencies, which are rows of one table and not three tables. A query that forgets
# `freq` interleaves an annual figure with the quarters of the same year.
assert_query "all three frequencies loaded" "
    SELECT uniqExact(freq) = 3 FROM \`$DB\`.bea_observations"
assert_query "the frequencies start where BEA says they do" "
    SELECT minIf(toYear(date), freq = 'A') = 1929
       AND minIf(toYear(date), freq = 'Q') = 1947
       AND minIf(toYear(date), freq = 'M') = 1959
    FROM \`$DB\`.bea_observations"
assert_query "the period string and the date agree" "
    SELECT count() = 0 FROM \`$DB\`.bea_observations
    WHERE toYear(date) != toUInt16(substring(period, 1, 4))
       OR (freq = 'Q' AND toQuarter(date) != toUInt8(substring(period, 6, 2)))
       OR (freq = 'M' AND toMonth(date) != toUInt8(substring(period, 6, 2)))
       OR (freq = 'A' AND (toMonth(date) != 1 OR toDayOfMonth(date) != 1))"
assert_query "quarterly and monthly periods are dated at the start" "
    SELECT count() = 0 FROM \`$DB\`.bea_observations WHERE toDayOfMonth(date) != 1"

# The registers. An observation of a series nobody describes is a parsing failure in
# SeriesRegister.txt, and it would show up as unreadable codes rather than as an error.
assert_query "every series with observations is described" "
    SELECT count() = 0 FROM (
        SELECT DISTINCT series FROM \`$DB\`.bea_observations
        WHERE series NOT IN (SELECT series FROM \`$DB\`.bea_series))"
assert_query "every table line names a series that exists" "
    SELECT count() = 0 FROM \`$DB\`.bea_table_lines
    WHERE series NOT IN (SELECT series FROM \`$DB\`.bea_series)"
assert_query "every table line belongs to a table that exists" "
    SELECT count() = 0 FROM \`$DB\`.bea_table_lines
    WHERE table_id NOT IN (SELECT table_id FROM \`$DB\`.bea_tables)"
assert_query "table 1.1.5 is gross domestic product" "
    SELECT table_title LIKE 'Table 1.1.5.%Gross Domestic Product%' FROM \`$DB\`.bea_tables
    WHERE table_id = 'T10105'"
# Parents are a pipe-separated list in the source and an array here. Reading it as one string
# left 332 series pointing at a parent like 'A014RC|A015RC' that does not exist, which is what
# this check is for.
# Thirty-one parent references point at codes BEA does not describe anywhere - 'A2099C',
# 'W380RC' and twenty-odd others appear only as somebody's parent, never as a row of
# SeriesRegister.txt. That is the source's own loose end rather than this loader's; the check is
# that it stays a loose end rather than becoming a hole.
assert_query "the hierarchy points at series that exist, bar the few BEA never describes" "
    SELECT count() < 60 FROM \`$DB\`.bea_series
    ARRAY JOIN parents AS p
    WHERE p NOT IN (SELECT series FROM \`$DB\`.bea_series)"
assert_query "some series really do have several parents" "
    SELECT countIf(length(parents) > 1) BETWEEN 100 AND 2000 FROM \`$DB\`.bea_series"
assert_query "'NONE' became an empty array rather than a series called NONE" "
    SELECT count() = 0 FROM \`$DB\`.bea_series WHERE has(parents, 'NONE')"

# Freshness. BEA publishes something most months; a quarterly estimate is out within a month of
# the quarter closing, so the newest quarter should never be more than five months old.
assert_query "the quarterly accounts are current" "
    SELECT max(date) > today() - INTERVAL 5 MONTH FROM \`$DB\`.bea_observations WHERE freq = 'Q'"
assert_query "the monthly accounts are current" "
    SELECT max(date) > today() - INTERVAL 4 MONTH FROM \`$DB\`.bea_observations WHERE freq = 'M'"

monitor_finish
