#!/usr/bin/env bash
# runner: inline
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init

# 4,705,412 prices, 11,570 markets, 1,218 commodities, 128 currencies on 2026-11-27.
assert_min_rows wfp_food_prices 4500000
assert_min_rows wfp_food_prices_markets 10000
assert_min_rows wfp_food_prices_commodities 1000
assert_min_rows wfp_food_prices_currencies 100

# The ledger has to agree with the tables. Every build replaces them, so a mismatch is a swap that
# did not finish, or a ledger row for a build that failed - not a double count.
assert_query "the newest build's price files sum to the table" "
    SELECT (SELECT sum(rows) FROM \`$DB\`.wfp_food_prices_files
            WHERE file LIKE 'wfp_food_prices_global_%'
              AND loaded_at = (SELECT max(loaded_at) FROM \`$DB\`.wfp_food_prices_files))
         = (SELECT count() FROM \`$DB\`.wfp_food_prices)"
assert_query "each year's rows match its file in the ledger" "
    SELECT count() = 0 FROM (
        SELECT file, rows FROM \`$DB\`.wfp_food_prices_files
        WHERE file LIKE 'wfp_food_prices_global_%'
          AND loaded_at = (SELECT max(loaded_at) FROM \`$DB\`.wfp_food_prices_files)) AS l
    FULL JOIN (SELECT concat('wfp_food_prices_global_', toString(toYear(date)), '.csv') AS file,
                      count() AS n FROM \`$DB\`.wfp_food_prices GROUP BY file) AS t USING (file)
    WHERE l.rows != t.n"
assert_query "the markets list matches the ledger" "
    SELECT (SELECT rows FROM \`$DB\`.wfp_food_prices_files WHERE file = 'wfp_markets_global.csv'
            ORDER BY loaded_at DESC LIMIT 1)
         = (SELECT count() FROM \`$DB\`.wfp_food_prices_markets)"

# One price per market, commodity, unit, price type, currency and month - the source's own key.
assert_unique wfp_food_prices "market_id, commodity_id, unit, price_type, currency, date"
assert_unique wfp_food_prices_markets market_id
assert_unique wfp_food_prices_commodities commodity_id

# WFP dates every monthly price on the 15th. Any other day means the date column moved.
assert_query "every price is dated the 15th of a month" "
    SELECT countIf(toDayOfMonth(date) != 15) = 0 FROM \`$DB\`.wfp_food_prices"
assert_query "the history starts in 1990" "
    SELECT min(date) = '1990-01-15' FROM \`$DB\`.wfp_food_prices"
# WFP's newest month lags by a few weeks and some countries report late; 75 days is generous and
# still catches a pipeline that stopped.
assert_query "the newest month is recent" "
    SELECT max(date) >= today() - 75 FROM \`$DB\`.wfp_food_prices"
assert_query "every month since 1990 has prices" "
    SELECT uniqExact(toStartOfMonth(date)) >= dateDiff('month', toDate('1990-01-01'), today()) - 3
    FROM \`$DB\`.wfp_food_prices"

# Read by position, so a shifted column would land in the wrong field; these catch it.
assert_query "every price names a market and a commodity in the lists" "
    SELECT count() = 0 FROM \`$DB\`.wfp_food_prices
    WHERE market_id NOT IN (SELECT market_id FROM \`$DB\`.wfp_food_prices_markets)
       OR commodity_id NOT IN (SELECT commodity_id FROM \`$DB\`.wfp_food_prices_commodities)"
assert_query "every currency is in the currency list" "
    SELECT count() = 0 FROM \`$DB\`.wfp_food_prices
    WHERE currency NOT IN (SELECT code FROM \`$DB\`.wfp_food_prices_currencies)"
assert_query "countries are ISO alpha-3 codes" "
    SELECT countIf(NOT match(country_iso3, '^[A-Z]{3}$')) = 0 FROM \`$DB\`.wfp_food_prices"
assert_query "price types and flags are the known ones" "
    SELECT countIf(price_type NOT IN ('Retail', 'Wholesale', 'Producer', 'Farm Gate')) = 0
       AND countIf(price_flag NOT IN ('actual', 'aggregate', 'actual,aggregate')) = 0
    FROM \`$DB\`.wfp_food_prices"
assert_query "prices are not negative" "
    SELECT countIf(price < 0) = 0 FROM \`$DB\`.wfp_food_prices"
# 2,455 of 4.7 M have no dollar price on 2026-11-27.
assert_query "almost every price has a dollar conversion" "
    SELECT countIf(usd_price IS NULL) / count() < 0.002 FROM \`$DB\`.wfp_food_prices"
assert_query "coordinates are on the globe" "
    SELECT countIf(abs(latitude) > 90 OR abs(longitude) > 180) = 0 FROM \`$DB\`.wfp_food_prices_markets"

monitor_finish
