#!/usr/bin/env bash
# runner: inline
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init

assert_min_rows noaa_gml_monthly 2500
assert_min_rows noaa_gml_annual 220
assert_min_rows noaa_gml_weekly 2700
assert_min_rows noaa_gml_daily 19900

# All eighteen files, and every data line of each became a row. The annual table is a join of
# two files per series, so it is checked against the larger of the pair.
assert_query "all eighteen source files are in the ledger" "
    SELECT count() = 18 FROM \`$DB\`.noaa_gml_files"
assert_query "the ledger counted what the tables hold" "
    SELECT (SELECT sum(rows) FROM \`$DB\`.noaa_gml_files WHERE tbl = 'noaa_gml_monthly') = (SELECT count() FROM \`$DB\`.noaa_gml_monthly)
       AND (SELECT sum(rows) FROM \`$DB\`.noaa_gml_files WHERE tbl = 'noaa_gml_weekly') = (SELECT count() FROM \`$DB\`.noaa_gml_weekly)
       AND (SELECT sum(rows) FROM \`$DB\`.noaa_gml_files WHERE tbl = 'noaa_gml_daily') = (SELECT count() FROM \`$DB\`.noaa_gml_daily)"
assert_query "every series is present" "
    SELECT groupArray(DISTINCT (gas, site)) = [('ch4','global'),('co2','global'),('co2','mlo'),('n2o','global'),('sf6','global')]
    FROM (SELECT gas, site FROM \`$DB\`.noaa_gml_monthly ORDER BY gas, site)"

# The sentinel rule. GML writes -9.99, -0.99, -1 and -999.99 for "no value"; a loader that kept
# one would put a negative concentration into an average. Nothing in these tables can be
# negative except a growth rate (methane's fell in 2000).
assert_query "no placeholder survived as a value" "
    SELECT (SELECT count() FROM \`$DB\`.noaa_gml_monthly
            WHERE average <= 0 OR trend <= 0 OR average_unc < 0 OR trend_unc < 0 OR sdev < 0) = 0
       AND (SELECT count() FROM \`$DB\`.noaa_gml_weekly
            WHERE average <= 0 OR one_year_ago <= 0 OR ten_years_ago <= 0 OR increase_since_1800 < 0) = 0
       AND (SELECT count() FROM \`$DB\`.noaa_gml_daily WHERE average <= 0 OR smoothed <= 0 OR trend <= 0) = 0
       AND (SELECT count() FROM \`$DB\`.noaa_gml_annual WHERE mean <= 0 OR mean_unc < 0 OR growth_unc < 0) = 0"

# The numbers, against values on GML's own pages. CO2 in ppm, methane in ppb, SF6 in ppt: a
# unit slip would be off by a factor of a thousand.
assert_query "CO2 in ppm (Mauna Loa reaches back to 312 in 1958)" "
    SELECT min(average) > 300 AND max(average) < 500 FROM \`$DB\`.noaa_gml_monthly WHERE gas = 'co2'"
assert_query "methane in ppb" "
    SELECT min(average) > 1550 AND max(average) < 2300 FROM \`$DB\`.noaa_gml_monthly WHERE gas = 'ch4'"
assert_query "SF6 in ppt" "
    SELECT min(average) > 3 AND max(average) < 30 FROM \`$DB\`.noaa_gml_monthly WHERE gas = 'sf6'"
assert_query "the Keeling curve starts in March 1958 at about 315 ppm" "
    SELECT month = '1958-03-01' AND average BETWEEN 315 AND 316.5
    FROM \`$DB\`.noaa_gml_monthly WHERE gas = 'co2' AND site = 'mlo' ORDER BY month LIMIT 1"
assert_query "the global CO2 growth rate goes back to 1959" "
    SELECT min(year) = 1959 FROM \`$DB\`.noaa_gml_annual WHERE gas = 'co2' AND site = 'global' AND growth IS NOT NULL"
assert_query "the 2024 global CO2 increase is the record GML reported" "
    SELECT argMax(year, growth) = 2024 AND max(growth) BETWEEN 3.6 AND 3.9
    FROM \`$DB\`.noaa_gml_annual WHERE gas = 'co2' AND site = 'global'"

# No gaps: GML interpolates missing months, so the monthly series are continuous.
assert_query "the monthly series have no missing months" "
    SELECT countIf(n != months) = 0 FROM
        (SELECT gas, site, count() AS n, dateDiff('month', min(month), max(month)) + 1 AS months
         FROM \`$DB\`.noaa_gml_monthly GROUP BY gas, site)"

# Freshness. The daily Mauna Loa file is regenerated every day and runs a day or two behind;
# the global monthly means lag by about three months, which is GML's processing time.
assert_query "the daily Mauna Loa measurements are current" "
    SELECT max(date) > today() - 10 FROM \`$DB\`.noaa_gml_daily WHERE site = 'mlo'"
assert_query "the global monthly means are no more than six months behind" "
    SELECT max(month) > today() - INTERVAL 6 MONTH FROM \`$DB\`.noaa_gml_monthly WHERE site = 'global' AND gas = 'co2'"
assert_fresh noaa_gml_files loaded_at '2 DAY'

monitor_finish
