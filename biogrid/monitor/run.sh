#!/usr/bin/env bash
# runner: inline
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init

assert_min_rows biogrid_interactions 2500000
assert_query "the newest release's line count matches the table" "
    SELECT (SELECT argMax(source_rows, loaded_at) FROM \`$DB\`.biogrid_releases FINAL) = (SELECT count() FROM \`$DB\`.biogrid_interactions)"
assert_query "loaded within two months" "
    SELECT max(loaded_at) >= now() - INTERVAL 62 DAY FROM \`$DB\`.biogrid_releases FINAL"
assert_unique biogrid_interactions interaction_id
# Read positionally: these would hold dates or symbols if the columns had shifted.
assert_query "system types are physical or genetic" "
    SELECT countIf(experimental_system_type NOT IN ('physical', 'genetic')) = 0 FROM \`$DB\`.biogrid_interactions"
assert_query "most interactions have a PubMed id" "
    SELECT countIf(pubmed_id IS NOT NULL) / count() > 0.9 FROM \`$DB\`.biogrid_interactions"
assert_query "human TP53 and MDM2 interact" "
    SELECT count() > 10 FROM \`$DB\`.biogrid_interactions
    WHERE tax_id_a = 9606 AND ((symbol_a = 'TP53' AND symbol_b = 'MDM2') OR (symbol_a = 'MDM2' AND symbol_b = 'TP53'))"
monitor_finish
