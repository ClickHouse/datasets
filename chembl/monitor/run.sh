#!/usr/bin/env bash
# runner: inline
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init

# Every table holds exactly the rows of the SQLite table it was copied from.
for f in "$DATASET_DIR"/chembl_*.sql; do
    t="$(basename "$f" .sql)"; [ "$t" != chembl_releases ] || continue
    assert_query "$t holds the release's rows" "
        SELECT (SELECT argMax(source_rows, loaded_at) FROM \`$DB\`.chembl_releases FINAL WHERE table_name = '${t#chembl_}')
             = (SELECT count() FROM \`$DB\`.$t)"
done
assert_min_rows chembl_activities 20000000
assert_min_rows chembl_molecule_dictionary 2000000
# Imatinib is CHEMBL941, an approved kinase inhibitor (max_phase 4).
assert_query "imatinib is CHEMBL941, approved" "
    SELECT count() = 1 AND toFloat64OrZero(any(max_phase)) = 4 FROM \`$DB\`.chembl_molecule_dictionary WHERE chembl_id = 'CHEMBL941'"
monitor_finish
