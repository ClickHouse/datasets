#!/usr/bin/env bash
# runner: inline
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init

assert_min_rows openfoodfacts_products 3500000

# The ledger has to agree with the table. The load replaces rather than appends, so a mismatch is
# not a double count - it is a swap that did not finish, or a ledger row for a load that failed.
assert_query "the newest export's product count matches the table" "
    SELECT (SELECT products FROM \`$DB\`.openfoodfacts_snapshots FINAL ORDER BY loaded_at DESC LIMIT 1)
         = (SELECT count() FROM \`$DB\`.openfoodfacts_products)"
# Open Food Facts rebuilds the export every night and the update asks every morning. Four days of
# slack covers an export job that skips a night or two and still catches an updater that stopped.
assert_query "the export is recent" "
    SELECT max(last_modified) >= now() - INTERVAL 4 DAY FROM \`$DB\`.openfoodfacts_snapshots FINAL"

# The source _id is the identity - the barcode, or org-<company>/<barcode> for a producer-platform
# copy - so it is unique. The export repeats a few ids and the load collapses them before the
# swap; a repeat here means that collapse did not happen or the replace left an older export.
# The barcode itself is not unique, because of those producer copies.
assert_unique openfoodfacts_products id
assert_query "public products are unique by barcode" "
    SELECT count() = uniqExact(code) FROM \`$DB\`.openfoodfacts_products WHERE id = code"
# One document in the 2026-11 export has a null _id and no barcode at all - a leftover with no
# identity, kept because it is in the export. More than a handful would be a broken export.
assert_query "products have a barcode" "
    SELECT countIf(code = '') <= 10 FROM \`$DB\`.openfoodfacts_products"

# The typed columns are extracted from doc. If the source renamed a field, JSONExtract would fill
# the column with defaults without a word - see CSVWithNames in the loader traps - so check that
# the fields almost every product has are actually populated.
assert_query "creation times were extracted" "
    SELECT countIf(created = 0) / count() < 0.001 FROM \`$DB\`.openfoodfacts_products"
assert_query "product names were extracted" "
    SELECT countIf(product_name != '') / count() > 0.8 FROM \`$DB\`.openfoodfacts_products"
assert_query "countries were extracted" "
    SELECT countIf(notEmpty(countries_tags)) / count() > 0.9 FROM \`$DB\`.openfoodfacts_products"
# 71% on 2026-11-26. Reading only the older `nutriments` shape gives 18%, which is the failure
# this exists to catch: the source moving nutrition somewhere the loader does not look.
assert_query "nutrition facts were extracted" "
    SELECT countIf(energy_kcal_100g IS NOT NULL) / count() > 0.6 FROM \`$DB\`.openfoodfacts_products"
assert_query "Nutri-Score grades were extracted" "
    SELECT countIf(nutriscore_grade IN ('a', 'b', 'c', 'd', 'e')) / count() > 0.2 FROM \`$DB\`.openfoodfacts_products"
# The column and the document must be the same product. On one barcode range only: `doc` is
# most of the table (84 GiB uncompressed) and the whole check took nine minutes. A prefix of the
# sort key reads a few granules, and a misaligned load would be misaligned everywhere.
assert_query "code matches the document" "
    SELECT count() > 1000 AND countIf(JSONExtractString(doc, 'code') != code) = 0
    FROM \`$DB\`.openfoodfacts_products WHERE code LIKE '3017%'"
# The two nutrition shapes have to agree on what a value means. Nutella's label says 539 kcal
# and 56.3 g of sugars per 100 g (2026-11). Ranges rather than the exact figures, because the
# entry is edited; a per-serving value (15 g) or a unit slip (kJ, mg) lands far outside them.
assert_query "Nutella has its label's nutrition facts" "
    SELECT energy_kcal_100g BETWEEN 500 AND 580 AND sugars_100g BETWEEN 50 AND 60
    FROM \`$DB\`.openfoodfacts_products WHERE code = '3017620422003'"

assert_query "nothing was created in the future" "
    SELECT max(created) <= now() + INTERVAL 1 DAY FROM \`$DB\`.openfoodfacts_products"
# Open Food Facts started in May 2012.
assert_query "nothing was created before Open Food Facts existed" "
    SELECT min(created) >= '2012-01-01' FROM \`$DB\`.openfoodfacts_products WHERE created > 0"
assert_query "someone edited a product in the last week" "
    SELECT max(last_modified) >= now() - INTERVAL 7 DAY FROM \`$DB\`.openfoodfacts_products"

log "products by type: $(ch_query "
    SELECT arrayStringConcat(groupArray(concat(product_type, ' ', toString(c))), ', ')
    FROM (SELECT product_type, count() AS c FROM \`$DB\`.openfoodfacts_products GROUP BY ALL ORDER BY c DESC)")"
monitor_finish
