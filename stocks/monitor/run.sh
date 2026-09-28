#!/usr/bin/env bash
# runner: inline
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
assert_min_rows stocks_daily 14910341
assert_min_rows stocks_intraday 28386526
assert_min_rows stocks_symbols 7084
assert_min_rows stocks_listings 17963
assert_min_rows stocks_intraday_symbols 38859

# The source is finished and will not change, so these are equalities, not bounds.
assert_query "the daily history is 1970 to 2006" "
    SELECT max(date) = toDate('2006-12-29') AND min(date) = toDate('1970-01-01')
    FROM \`$DB\`.stocks_daily"
assert_query "every symbol/day appears once" "
    SELECT count() = uniqExact((symbol, date)) FROM \`$DB\`.stocks_daily"
assert_query "every priced day has a symbol we can name" "
    SELECT count() = 0 FROM \`$DB\`.stocks_daily
    WHERE symbol NOT IN (SELECT symbol FROM \`$DB\`.stocks_symbols)"
# The per-symbol counts the source publishes match the data symbol for symbol, so this is the check
# that the intraday load is whole - it would catch a zip that unpacked short.
assert_query "every intraday symbol-year holds the number of quotes the source promised" "
    SELECT count() = 0 FROM (
        SELECT year, symbol, quotes FROM \`$DB\`.stocks_intraday_symbols
    ) AS s LEFT JOIN (
        SELECT toYear(time) AS year, symbol, count() AS loaded
        FROM \`$DB\`.stocks_intraday GROUP BY year, symbol
    ) AS d USING (year, symbol)
    WHERE quotes != loaded"
assert_query "intraday quotes fall in the New York session" "
    SELECT countIf(toHour(time) < 9 OR toHour(time) > 16) / count() < 0.01
    FROM \`$DB\`.stocks_intraday"
assert_query "prices are prices" "
    SELECT countIf(price < 0) = 0 AND max(price) < 1000000 FROM \`$DB\`.stocks_daily"
assert_query "the five markets are all listed" "
    SELECT uniqExact(market) = 5 FROM \`$DB\`.stocks_listings"
monitor_finish
