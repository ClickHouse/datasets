#!/usr/bin/env bash
# runner: inline
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init

assert_min_rows faostat_observations 150000000
assert_min_rows faostat_datasets 60

# The reconciliation FAO hands you. Its bulk catalogue declares FileRows for every domain, so
# unlike almost every other source here there is an independent count to check the load against.
# A domain that lost rows to a parse error shows up immediately.
assert_query "every domain loaded exactly the rows FAO declares" "
    SELECT countIf(rows_loaded != rows_declared) = 0 FROM \`$DB\`.faostat_datasets FINAL
    WHERE rows_declared > 0"
assert_query "the ledger agrees with the table" "
    SELECT countIf(d.rows_loaded != o.n) = 0 FROM \`$DB\`.faostat_datasets AS d FINAL
    INNER JOIN (SELECT dataset, count() AS n FROM \`$DB\`.faostat_observations
                GROUP BY dataset) AS o ON o.dataset = d.code"
assert_query "every domain in the catalogue loaded something" "
    SELECT countIf(rows_loaded = 0) = 0 FROM \`$DB\`.faostat_datasets FINAL"

# The common dimensions. Most domains have an area, an item and a year; the trade matrices and
# the household surveys do not, and those are the documented exceptions rather than a parse
# failure - so this checks the *proportion*, which a broken header would move at once.
# 45% of all observations have no area, and that is the trade matrix rather than a fault: TM is
# 52 million rows reporting a pair of countries, and the investment flows domain another 13
# million. Both put their countries in `dims`. Checked on the domains that do report an area.
assert_query "the domains that report an area almost all do" "
    SELECT countIf(area = '') / count() < 0.02 FROM \`$DB\`.faostat_observations
    WHERE dataset NOT IN ('TM', 'EA', 'RFM', 'FT', 'FDIQ', 'FDI', 'FS', 'HS')"
assert_query "most observations have an item" "
    SELECT countIf(item != '') / count() > 0.7 FROM \`$DB\`.faostat_observations"
# The unit is empty for 8% of rows, which is the index domains - TI and QI publish index numbers
# whose base is in the element rather than a unit. The element is the column that is always
# there: 0.07% without one.
assert_query "every observation has an element" "
    SELECT countIf(element = '') / count() < 0.01 FROM \`$DB\`.faostat_observations"
assert_query "the unit is missing only where an index makes it meaningless" "
    SELECT countIf(unit = '') / count() < 0.12 FROM \`$DB\`.faostat_observations"
# 1947 to 2100. The OA domain is population projections and runs to the end of the century -
# 11,223 rows that look like typos and are not - and nine rows of the employment domain start in
# 1947, fourteen years before the rest of FAOSTAT.
assert_query "the years are plausible" "
    SELECT countIf(year != 0 AND (year < 1945 OR year > 2110)) = 0
    FROM \`$DB\`.faostat_observations"
assert_query "the projections really do run to 2100" "
    SELECT max(year) = 2100 FROM \`$DB\`.faostat_observations WHERE dataset = 'OA'"
assert_query "the trade matrix reports two countries and no area" "
    SELECT countIf(area != '') = 0 AND countIf(dims['Partner Countries'] = '') = 0
    FROM \`$DB\`.faostat_observations WHERE dataset = 'TM' LIMIT 1000000"

# Values. FAO writes an empty value where a figure is withheld or does not apply; a flag of 'M'
# says so. Nothing should have become a zero that was not one.
assert_query "missing values are null" "
    SELECT countIf(value IS NULL) > 0 FROM \`$DB\`.faostat_observations"
assert_query "the flags are FAO's" "
    SELECT countIf(flag NOT IN ('', 'A', 'E', 'I', 'M', 'X', 'T', 'P', 'B', 'N', 'Q', 'G')) /
           count() < 0.01 FROM \`$DB\`.faostat_observations"

# The numbers, against figures anyone can check against FAO's own site. World wheat production
# was 222 million tonnes in 1961 and about 795 million in 2023.
assert_query "world wheat production in 1961 is 222 million tonnes" "
    SELECT round(value / 1000000) = 222 FROM \`$DB\`.faostat_observations
    WHERE dataset = 'QCL' AND area = 'World' AND item = 'Wheat'
      AND element = 'Production' AND year = 1961"
assert_query "world wheat production has roughly tripled since 1961" "
    SELECT maxIf(value, year >= 2020) / minIf(value, year = 1961) BETWEEN 3 AND 4
    FROM \`$DB\`.faostat_observations
    WHERE dataset = 'QCL' AND area = 'World' AND item = 'Wheat' AND element = 'Production'"
assert_query "the aggregate areas are there and are distinguishable" "
    SELECT count() > 0 FROM \`$DB\`.faostat_observations
    WHERE dataset = 'QCL' AND area = 'World' AND toUInt32OrZero(area_code) >= 5000"
# China is an aggregate with a country's code, and the arithmetic says so: every sub-5000 area
# minus area 351 equals FAO's own World figure, and with 351 in it does not. If FAO ever
# renumbers, this is where it shows.
assert_query "every country except the China aggregate sums to FAO's World" "
    SELECT abs(sumIf(value, toUInt32OrZero(area_code) < 5000 AND area_code != '351')
               - anyIf(value, area = 'World')) / anyIf(value, area = 'World') < 0.02
    FROM \`$DB\`.faostat_observations
    WHERE dataset = 'QCL' AND item = 'Wheat' AND element = 'Production' AND year = 2022"
assert_query "an element is not a unit: one item has several" "
    SELECT uniqExact(unit) > 1 FROM \`$DB\`.faostat_observations
    WHERE dataset = 'QCL' AND item = 'Wheat' AND area = 'World'"

# Freshness. FAO updates something most months; a year without any release means the catalogue
# stopped being read.
assert_query "something was released in the last year" "
    SELECT max(updated) > today() - 365 FROM \`$DB\`.faostat_datasets FINAL"
assert_fresh faostat_datasets loaded_at '9 DAY'

monitor_finish
