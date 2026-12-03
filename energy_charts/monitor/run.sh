#!/usr/bin/env bash
# runner: inline
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
assert_min_rows energy_charts 50000000
# Fifteen bidding zones of the fifty-seven the API serves, because the rest are licensed for
# private use only; see energy_charts_price.sql. Eleven mostly-hourly years and one quarter-hourly
# one is about 2.2 million rows.
assert_min_rows energy_charts_price 1500000
assert_min_rows energy_charts_cross_border 10000000
assert_min_rows energy_charts_installed 5000
assert_min_rows energy_charts_series 500

# The ledger against the tables. Three counts of the same inserts: what the response contained,
# what the ledger recorded, and what is in the table. The failure this catches is the quiet one -
# a request that returns 200 with nothing in it and a loader that records the year as done.
assert_query "the ledger and the power table agree on how many rows there are" "
    WITH (SELECT sum(rows) FROM \`$DB\`.energy_charts_loaded FINAL
          WHERE endpoint = 'public_power') AS claimed,
         (SELECT count() FROM \`$DB\`.energy_charts) AS actual
    SELECT claimed > 0 AND abs(actual - claimed) / claimed < 0.001"
assert_query "the ledger and the cross-border table agree" "
    WITH (SELECT sum(rows) FROM \`$DB\`.energy_charts_loaded FINAL
          WHERE endpoint IN ('cbet', 'cbpf')) AS claimed,
         (SELECT count() FROM \`$DB\`.energy_charts_cross_border) AS actual
    SELECT claimed > 0 AND abs(actual - claimed) / claimed < 0.001"
assert_query "no unit was recorded twice" "
    SELECT count() = uniqExact((endpoint, country, year)) FROM \`$DB\`.energy_charts_loaded FINAL"

# LICENSING. Day-ahead prices are CC BY only for the zones Bundesnetzagentur republishes; for the
# rest the source states "private and internal use only ... external or commercial purposes is
# expressly prohibited". Nothing with that license may be in a table this collection publishes,
# and this is the check that says so. It reads the license the source itself returned, stored in
# energy_charts_series, rather than a list written here.
assert_query "every published price zone is licensed CC BY" "
    SELECT countIf(license NOT LIKE 'CC BY%') = 0
    FROM \`$DB\`.energy_charts_series FINAL
    WHERE endpoint = 'price'
      AND country IN (SELECT DISTINCT bidding_zone FROM \`$DB\`.energy_charts_price)"
assert_query "the restricted zones really were skipped" "
    SELECT count() > 10 FROM \`$DB\`.energy_charts_series FINAL
    WHERE endpoint = 'price' AND license NOT LIKE 'CC BY%'
      AND country NOT IN (SELECT DISTINCT bidding_zone FROM \`$DB\`.energy_charts_price)"

# Scope. The same trap EIA-930 sets: 'eu' and 'all' sit in the country column beside the countries
# they are made of, and a sum over the column without a filter counts them twice.
assert_query "scopes are the two levels the source mixes" "
    SELECT countIf(scope NOT IN ('country', 'aggregate')) = 0 FROM \`$DB\`.energy_charts"
assert_query "the aggregates are exactly eu and all" "
    SELECT countIf(country NOT IN ('eu', 'all')) = 0
    FROM (SELECT DISTINCT country FROM \`$DB\`.energy_charts WHERE scope = 'aggregate')"

# Every series id in the data has to be one the source described, which is what makes
# energy_charts_series a dictionary rather than a decoration.
assert_query "every series in the power table is one the source described" "
    SELECT countIf(series NOT IN (
        SELECT series FROM \`$DB\`.energy_charts_series FINAL WHERE endpoint = 'public_power')) = 0
    FROM (SELECT DISTINCT series FROM \`$DB\`.energy_charts)"
assert_query "units are megawatts, or percent for the two share series" "
    SELECT countIf(unit NOT IN ('MW', '%')) = 0
       AND countIf(unit = '%' AND series NOT LIKE '%share%') = 0
    FROM \`$DB\`.energy_charts"

# Physics and arithmetic.
# Germany's load runs 35-85 GW. The median, not the mean, for the reason eia930 states.
assert_query "German load is tens of gigawatts" "
    SELECT median(value) BETWEEN 40000 AND 80000
    FROM \`$DB\`.energy_charts WHERE country = 'de' AND series = 'load'"
# Solar is zero at night everywhere, and in Germany it is tens of gigawatts at midday in June.
assert_query "German solar follows the sun" "
    WITH (SELECT avg(value) FROM \`$DB\`.energy_charts
          WHERE country = 'de' AND series = 'solar' AND toHour(time) = 11 AND toMonth(time) = 6) AS noon,
         (SELECT avg(value) FROM \`$DB\`.energy_charts
          WHERE country = 'de' AND series = 'solar' AND toHour(time) = 1) AS night
    SELECT noon > 15000 AND night < 50"
# France is nuclear and Poland is coal, and if that ever stops being true of this table it is the
# series mapping that broke, not the French grid.
assert_query "France runs on nuclear and Poland on coal" "
    WITH (SELECT sumIf(value, series = 'nuclear') / sum(value) FROM \`$DB\`.energy_charts
          WHERE country = 'fr' AND unit = 'MW' AND value > 0
            AND series NOT IN ('load', 'residual_load', 'cross_border_electricity_trading')) AS fr_nuc,
         (SELECT sumIf(value, series LIKE 'fossil_%coal%') / sum(value) FROM \`$DB\`.energy_charts
          WHERE country = 'pl' AND unit = 'MW' AND value > 0
            AND series NOT IN ('load', 'residual_load', 'cross_border_electricity_trading')) AS pl_coal
    SELECT fr_nuc > 0.5 AND pl_coal > 0.5"
# The renewable share is a percentage and behaves like one. It can exceed 100 - a country
# exporting a surplus of wind generates more renewable energy than it consumes - so the ceiling is
# generous; what this catches is the column arriving as a fraction, or as megawatts.
# A share of load can exceed 100% - renewables above domestic demand, with the surplus
# exported - so the ceiling is not a law, and Energy-Charts' own arithmetic goes further than
# that when the load it divides by is near zero: North Macedonia has 312 readings above 250%
# and one of 3,043,813%. 966 of 11,884,067 values, eight in a hundred thousand. Bounded, with
# the mean still held, which is what would move if the unit changed.
assert_query "the renewable share is a percentage" "
    SELECT min(value) >= -5 AND avg(value) BETWEEN 10 AND 80
       AND countIf(value > 250) / count() < 0.001
    FROM \`$DB\`.energy_charts WHERE unit = '%'"

# Cross-border flows are the strongest check here, because every border is reported twice, once
# from each side, and the two have to cancel. They are not identical - the countries round and
# publish separately - so this asks that they agree, not that they match.
#
# `countIf(...) / count()`, not `avgIf(1, ...)`. avgIf averages its argument over the rows that
# match, so with no row matching it is 0/0 - nan - and `nan < 0.05` is false. The check failed
# precisely when the data was perfect, which is what it had been doing: all 35,136 hours of the
# German-French border in 2024 cancel to within 0.2 MW.
assert_query "a border reported from both sides cancels" "
    WITH both AS (
        SELECT a.time AS t, a.value AS v, b.value AS w
        FROM \`$DB\`.energy_charts_cross_border a
        INNER JOIN \`$DB\`.energy_charts_cross_border b
            ON a.time = b.time AND a.country = b.neighbour AND a.neighbour = b.country AND a.kind = b.kind
        WHERE a.kind = 'physical' AND a.country = 'de' AND a.neighbour = 'fr' AND toYear(a.time) = 2024
    )
    SELECT count() > 1000 AND countIf(abs(v + w) > 0.2) / count() < 0.05 FROM both"
# The source's own 'sum' series, stored with an empty neighbour, should be the sum of the named
# borders beside it. A disagreement means the aggregate and its parts have drifted apart.
assert_query "the net-over-all-borders row matches the borders" "
    WITH (SELECT sum(value) FROM \`$DB\`.energy_charts_cross_border
          WHERE kind = 'physical' AND country = 'de' AND neighbour = '' AND toYear(time) = 2024) AS total,
         (SELECT sum(value) FROM \`$DB\`.energy_charts_cross_border
          WHERE kind = 'physical' AND country = 'de' AND neighbour != '' AND toYear(time) = 2024) AS parts
    SELECT abs(total - parts) / abs(total) < 0.05"
assert_query "no border partner is unnamed" "
    SELECT countIf(NOT match(neighbour, '^[a-z]{2}(-[a-z]{2})?\$')) = 0
    FROM \`$DB\`.energy_charts_cross_border WHERE neighbour != ''"

# Prices. Negative prices are real and must survive; a table without them has been clipped.
assert_query "negative day-ahead prices are there" "
    SELECT countIf(price < 0) > 1000 AND min(price) > -1000 AND max(price) < 5000
    FROM \`$DB\`.energy_charts_price"
assert_query "German prices average something like a European power price" "
    SELECT avg(price) BETWEEN 20 AND 300
    FROM \`$DB\`.energy_charts_price WHERE bidding_zone = 'DE-LU'"

# Installed capacity: the denominator, and it has to be bigger than the generation it explains.
assert_query "German solar capacity exceeds German solar output" "
    WITH (SELECT max(value) * 1000 FROM \`$DB\`.energy_charts_installed
          WHERE country = 'de' AND time_step = 'yearly' AND series = 'solar_ac') AS cap_mw,
         (SELECT max(value) FROM \`$DB\`.energy_charts
          WHERE country = 'de' AND series = 'solar') AS peak_mw
    SELECT cap_mw > peak_mw AND peak_mw > 20000"
assert_query "the planned capacity series are labelled as planned" "
    SELECT countIf(period > today() AND series NOT LIKE '%planned%') = 0
    FROM \`$DB\`.energy_charts_installed"

assert_query "the history starts in 2015 and reaches this week" "
    SELECT min(time) < toDateTime('2016-01-01 00:00:00')
       AND max(time) >= now() - INTERVAL 7 DAY
    FROM \`$DB\`.energy_charts"
assert_fresh energy_charts time '7 DAY'
monitor_finish
