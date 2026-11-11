#!/usr/bin/env bash
# runner: inline
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init

assert_min_rows eurostat_observations 500000000
assert_min_rows eurostat_series 20000000
assert_min_rows eurostat_datasets 7000
assert_min_rows eurostat_codes 100000

# Every observation belongs to a series and a dataset that are described. A dataset whose header
# failed to parse would load its observations and no series, which is the failure this catches -
# the rows would be there and nothing would say what they are of.
assert_query "every dataset with observations has series" "
    SELECT count() = 0 FROM \`$DB\`.eurostat_datasets FINAL
    WHERE observations > 0 AND series = 0"
assert_query "every dataset with series has a dimension list" "
    SELECT count() = 0 FROM \`$DB\`.eurostat_datasets FINAL
    WHERE series > 0 AND length(dimensions) = 0"
assert_query "the ledger counted what the table holds" "
    SELECT countIf(d.observations != o.n) = 0 FROM \`$DB\`.eurostat_datasets AS d FINAL
    INNER JOIN (SELECT dataset, count() AS n FROM \`$DB\`.eurostat_observations
                GROUP BY dataset) AS o ON o.dataset = d.code"
assert_query "most datasets have a title" "
    SELECT countIf(title = '') / count() < 0.2 FROM \`$DB\`.eurostat_datasets FINAL"

# The unpivot. A row is kept only if it has a value or a flag, so a row with neither means the
# filter stopped working and the table is about to grow by an order of magnitude.
assert_query "no row says nothing" "
    SELECT count() = 0 FROM \`$DB\`.eurostat_observations
    WHERE value IS NULL AND flags = ''"
assert_query "the missing-with-a-reason rows survived" "
    SELECT count() > 100000 FROM \`$DB\`.eurostat_observations
    WHERE value IS NULL AND flags != ''"
assert_query "':' never became a number" "
    SELECT count() = 0 FROM \`$DB\`.eurostat_observations WHERE isNaN(value)"

# Periods. A dataset can mix frequencies, so the type is derived from the shape of the label and
# has to agree with the date; '?' means a period format nobody has seen before.
assert_query "every period was recognised" "
    SELECT count() = 0 FROM \`$DB\`.eurostat_observations WHERE period_type = '?'"
assert_query "the period types are the six Eurostat uses" "
    SELECT count() = 0 FROM \`$DB\`.eurostat_observations
    WHERE period_type NOT IN ('A', 'S', 'Q', 'M', 'W', 'D')"
# Weeks are excluded on purpose: ISO week 1 of 2020 begins on 30 December 2019, so the year of
# the date and the year in the label legitimately differ for about a million rows a decade.
assert_query "the period label and the date agree" "
    SELECT count() = 0 FROM \`$DB\`.eurostat_observations
    WHERE period_type != 'W' AND toYear(date) != toUInt16OrZero(substring(period, 1, 4))"
assert_query "weeks begin on a Monday, within a few days of their own year" "
    SELECT countIf(toDayOfWeek(date) != 1) = 0
       AND countIf(abs(toYear(date) - toUInt16OrZero(substring(period, 1, 4))) > 1) = 0
    FROM \`$DB\`.eurostat_observations WHERE period_type = 'W'"
assert_query "annual, quarterly, monthly periods start where they should" "
    SELECT countIf(period_type = 'A' AND (toMonth(date) != 1 OR toDayOfMonth(date) != 1)) = 0
       AND countIf(period_type = 'Q' AND toMonth(date) NOT IN (1, 4, 7, 10)) = 0
       AND countIf(period_type = 'M' AND toDayOfMonth(date) != 1) = 0
    FROM \`$DB\`.eurostat_observations"
assert_query "no date fell back to 1900" "
    SELECT count() = 0 FROM \`$DB\`.eurostat_observations WHERE date = '1900-01-01'"

# The dimensions. `series` is a comma-joined list and `dims` is it taken apart; if the two ever
# disagree the map is built against the wrong header and every filter on a dimension is wrong.
assert_query "the dimension map has as many entries as the key has parts" "
    SELECT count() = 0 FROM \`$DB\`.eurostat_series
    WHERE length(dims) != length(splitByChar(',', series))"
assert_query "geo is a dimension of almost everything" "
    SELECT countIf(has(dimensions, 'geo')) / count() > 0.85
    FROM \`$DB\`.eurostat_datasets FINAL WHERE series > 0"
assert_query "the geo codes resolve" "
    SELECT count() > 500 FROM \`$DB\`.eurostat_codes WHERE dimension = 'geo'"
assert_query "Germany is DE and the euro area is there" "
    SELECT countIf(code = 'DE' AND label LIKE 'German%') = 1
       AND countIf(startsWith(code, 'EA')) > 0
    FROM \`$DB\`.eurostat_codes WHERE dimension = 'geo'"

# The numbers, against figures anyone can check. German GDP at current prices passed three
# trillion euro in 2017 and the harmonised index of consumer prices is on 2015 = 100.
assert_query "German GDP is in the trillions of euro" "
    SELECT max(value) BETWEEN 3000000 AND 9000000 FROM \`$DB\`.eurostat_observations
    WHERE dataset = 'NAMA_10_GDP' AND series = 'A,CP_MEUR,B1GQ,DE'"
assert_query "the harmonised price index is around 100" "
    SELECT avg(value) BETWEEN 50 AND 200 FROM \`$DB\`.eurostat_observations
    WHERE dataset = 'PRC_HICP_MIDX' AND series = 'M,I15,CP00,DE' AND value IS NOT NULL"

# Freshness. Eurostat publishes something most working days.
assert_query "something was published in the last week" "
    SELECT max(last_data_change) > now() - INTERVAL 7 DAY FROM \`$DB\`.eurostat_datasets FINAL"
assert_fresh eurostat_datasets loaded_at '3 DAY'

monitor_finish
