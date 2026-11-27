#!/usr/bin/env bash
# runner: inline
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init

# Measured on the first full build (2026-11-27): 64,639,993 reports, 238,556 station-years,
# 994,058 shortages, 14,704 closures, from twenty files.
assert_min_rows fr_fuel_prices 64000000
assert_min_rows fr_fuel_prices_stations 230000
assert_min_rows fr_fuel_prices_outages 900000
assert_min_rows fr_fuel_prices_files 20

# Every year since 2007, none missing. The current year's file appears in the first days of
# January, so the bound allows a week.
assert_query "every year from 2007 to now has its file" "
    SELECT min(year) = 2007 AND uniqExact(year) = max(year) - 2006
       AND max(year) >= toYear(now() - INTERVAL 7 DAY)
    FROM \`$DB\`.fr_fuel_prices_files"

# The ledger against the tables, year by year. Both sides are rebuilt together, so a mismatch
# means a swap went in half-done or a table was touched outside the loader.
for pair in "fr_fuel_prices prices" "fr_fuel_prices_stations stations" \
            "fr_fuel_prices_outages outages" "fr_fuel_prices_closures closures"; do
    t="${pair% *}"; c="${pair#* }"
    assert_query "$t holds, per year, exactly the rows the parser counted" "
        SELECT count() = 0 FROM \`$DB\`.fr_fuel_prices_files AS f
        LEFT JOIN (SELECT year, count() AS n FROM \`$DB\`.$t GROUP BY year) AS t USING year
        WHERE f.$c != t.n"
done

# Nightly rebuild of a file regenerated nightly: two days old means the update has stopped.
assert_fresh fr_fuel_prices time '3 DAY'
assert_fresh fr_fuel_prices_files loaded_at '2 DAY'

# The 2022 unit change. If it were missed, 2007-2021 would read as a thousand euros a litre, or
# 2022 on as a thousandth of a euro; the national average must sit in a sane band every year.
assert_query "the yearly average price is between 0.8 and 2.5 euros in every year" "
    SELECT countIf(a NOT BETWEEN 0.8 AND 2.5) = 0
    FROM (SELECT year, avg(toFloat64(price)) AS a FROM \`$DB\`.fr_fuel_prices GROUP BY year)"
assert_query "implausible prices stay rare (under 0.05%)" "
    SELECT countIf(price < 0.3 OR price > 4) / count() < 0.0005 FROM \`$DB\`.fr_fuel_prices"
assert_query "only the six known fuels" "
    SELECT arraySort(groupUniqArray(fuel)) = ['E10', 'E85', 'GPLc', 'Gazole', 'SP95', 'SP98']
    FROM \`$DB\`.fr_fuel_prices"
assert_query "every price's station is described in the same year's file" "
    SELECT count() = 0 FROM (SELECT DISTINCT year, station_id FROM \`$DB\`.fr_fuel_prices) AS p
    LEFT ANTI JOIN \`$DB\`.fr_fuel_prices_stations AS s USING (year, station_id)"
assert_query "a report's timestamp is in its file's year" "
    SELECT countIf(toYear(time) != year) = 0 FROM \`$DB\`.fr_fuel_prices"
assert_query "nearly every station has coordinates" "
    SELECT countIf(latitude IS NULL) / count() < 0.01 FROM \`$DB\`.fr_fuel_prices_stations"

monitor_finish
