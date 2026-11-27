#!/usr/bin/env bash
# runner: inline
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init

# 349,024 on 2026-11-27.
assert_min_rows open_prices 300000

# The ledger has to agree with the table. The load replaces rather than appends, so a mismatch is
# a swap that did not finish or a ledger row for a load that failed - not a double count.
assert_query "the newest export's price count matches the table" "
    SELECT (SELECT prices FROM \`$DB\`.open_prices_snapshots FINAL ORDER BY loaded_at DESC LIMIT 1)
         = (SELECT count() FROM \`$DB\`.open_prices)"
# The export is regenerated daily but its newest price trailed the clock by five days on
# 2026-11-27; three weeks catches an export that stopped without crying wolf over a slow week.
assert_query "the export holds recent prices" "
    SELECT max(created) >= now() - INTERVAL 21 DAY FROM \`$DB\`.open_prices"

assert_unique open_prices id
assert_query "a price is either a barcode or a category" "
    SELECT countIf(type = 'PRODUCT' AND product_code = '') = 0
       AND countIf(type = 'CATEGORY' AND category_tag = '') = 0
       AND countIf(type NOT IN ('PRODUCT', 'CATEGORY')) = 0
    FROM \`$DB\`.open_prices"
# The typed columns come from the Parquet by name; if one were renamed upstream the load would
# fail, but if one stopped being filled it would not. These are the ones every row has.
assert_query "every price has a currency, a creation time and an owner" "
    SELECT countIf(currency = '') / count() < 0.002
       AND countIf(created < '2023-01-01') = 0
       AND countIf(owner = '') = 0
    FROM \`$DB\`.open_prices"
assert_query "almost every price has a location" "
    SELECT countIf(location_id IS NULL) / count() < 0.001 FROM \`$DB\`.open_prices"
assert_query "almost every barcode resolved to an Open Food Facts product" "
    SELECT countIf(product_id IS NULL AND type = 'PRODUCT') / countIf(type = 'PRODUCT') < 0.05
    FROM \`$DB\`.open_prices"
assert_query "dates are not in the future" "
    SELECT countIf(date > today() + 1) = 0 FROM \`$DB\`.open_prices"
assert_query "country codes are two letters" "
    SELECT countIf(location_osm_address_country_code != ''
                   AND NOT match(location_osm_address_country_code, '^[A-Z]{2}$')) = 0
    FROM \`$DB\`.open_prices"

monitor_finish
