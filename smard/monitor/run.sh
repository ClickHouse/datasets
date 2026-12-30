#!/usr/bin/env bash
# runner: inline
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init

assert_min_rows smard 50000000
assert_min_rows smard_capacity 1000
assert_min_rows smard_costs 2000

# What the source returned against what the tables hold, for the quarters that are over.
assert_query "every closed quarter holds as many values as the source returned" "
    SELECT count() > 0 AND countIf(abs(toInt64(l.v) - toInt64(t.v)) > 0.001 * l.v) = 0
    FROM (SELECT region, category, period_from AS q, values AS v FROM \`$DB\`.smard_loaded FINAL
          WHERE table = 'smard' AND values > 0 AND period_to < today() - 3) AS l
    LEFT JOIN (SELECT region, category, toDate(toStartOfQuarter(toTimeZone(time, 'Europe/Berlin'))) AS q,
                      uniqExact(series, partner, time) AS v
               FROM \`$DB\`.smard GROUP BY region, category, q
               SETTINGS max_bytes_before_external_group_by = 3000000000) AS t USING (region, category, q)"
assert_query "every region has every quarter since 2015" "
    SELECT count() = 11 AND min(n) >= dateDiff('quarter', toDate('2015-01-01'), today())
    FROM (SELECT region, uniqExact(period_from) AS n FROM \`$DB\`.smard_loaded WHERE table = 'smard' GROUP BY region)"

# The four German control areas add up to Germany.
assert_query "the control areas add up to the country" "
    SELECT abs(sumIf(value, region = 'DE') / sumIf(value, region != 'DE') - 1) < 0.01
    FROM \`$DB\`.smard FINAL
    WHERE category = 'actual_consumption' AND series = 'grid_load' AND toYear(time) = 2024
      AND region IN ('DE', '50Hertz', 'Amprion', 'TenneT', 'TransnetBW')"
assert_query "the borders add up to the net export" "
    SELECT abs(sumIf(value, series = 'net_export') / sumIf(value, series != 'net_export') - 1) < 0.01
    FROM \`$DB\`.smard FINAL
    WHERE category = 'cross_border_physical_flows' AND region = 'DE' AND toYear(time) = 2024"
assert_query "imports are negative and exports positive" "
    SELECT countIf(series = 'import' AND value > 0) + countIf(series = 'export' AND value < 0) = 0
    FROM \`$DB\`.smard WHERE category = 'cross_border_physical_flows'"
assert_query "German load is around 460 TWh a year" "
    SELECT sum(value) / 1e6 BETWEEN 400 AND 560 FROM \`$DB\`.smard FINAL
    WHERE category = 'actual_consumption' AND series = 'grid_load' AND region = 'DE' AND toYear(time) = 2024"
assert_query "the sun sets on photovoltaics" "
    SELECT avgIf(value, toHour(time) = 11) > 1000 AND avgIf(value, toHour(time) = 0) < 10
    FROM \`$DB\`.smard WHERE category = 'actual_generation' AND series = 'photovoltaics' AND region = 'DE'"

# Licence: day-ahead prices are not loaded, see README.
assert_query "no wholesale prices" "
    SELECT countIf(category LIKE '%price%') = 0 FROM (SELECT DISTINCT category FROM \`$DB\`.smard)"

# The source against series.tsv: a new series or region is not loaded until it is added there.
if new="$(python3 "$DATASET_DIR/tools/series.py" --check 2>&1)"; then
    if [ -z "$new" ]; then monitor_ok "the source has no series we do not know"
    else monitor_fail "the source has series that series.tsv lacks: $(head -5 <<<"$new" | paste -sd';')"; fi
else
    monitor_fail "could not read SMARD's catalog: $(tail -1 <<<"$new")"
fi

# Load, because it arrives within hours everywhere. Wind and solar are published days late by some
# operators: on 2026-12-30 TenneT's were 2.5 days behind and Amprion's solar 1.5, at the source too.
assert_query "consumption is fresh in all German control areas" "
    SELECT count() = 4 AND min(t) >= now() - INTERVAL 12 HOUR
    FROM (SELECT region, max(time) AS t FROM \`$DB\`.smard
          WHERE category = 'actual_consumption' AND series = 'grid_load'
            AND region IN ('50Hertz', 'Amprion', 'TenneT', 'TransnetBW') GROUP BY region)"
assert_query "solar generation is at most a week behind" "
    SELECT count() = 4 AND min(t) >= now() - INTERVAL 7 DAY
    FROM (SELECT region, max(time) AS t FROM \`$DB\`.smard
          WHERE category = 'actual_generation' AND series = 'photovoltaics'
            AND region IN ('50Hertz', 'Amprion', 'TenneT', 'TransnetBW') GROUP BY region)"
monitor_finish
