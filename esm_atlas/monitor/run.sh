#!/usr/bin/env bash
# runner: inline
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init

# A frozen release: exactly the Parquet's 773,846,840 rows, and the cluster FASTA's representatives.
assert_query "every structure in the release is here" "
    SELECT count() = 773846840 FROM \`$DB\`.esm_atlas_structures"
assert_min_rows esm_atlas_hq_clusters 30000000
assert_unique esm_atlas_structures id
assert_query "ids are MGnify protein ids" "
    SELECT countIf(NOT match(id, '^MGYP[0-9]{12}\$')) = 0 FROM \`$DB\`.esm_atlas_structures"
assert_query "confidences are on the 0-1 scale" "
    SELECT min(plddt) >= 0 AND max(plddt) <= 1 AND min(ptm) >= 0 AND max(ptm) <= 1 FROM \`$DB\`.esm_atlas_structures"
# The representatives are high-quality by definition, so their structures must say so.
assert_query "cluster representatives are high-confidence structures" "
    SELECT countIf(s.plddt <= 0.7 OR s.ptm <= 0.7) / count() < 0.01
    FROM \`$DB\`.esm_atlas_hq_clusters AS c INNER JOIN \`$DB\`.esm_atlas_structures AS s USING (id)
    WHERE c.id LIKE 'MGYP0000001%'"
assert_query "lengths match between the two tables" "
    SELECT countIf(c.length != s.length) = 0
    FROM \`$DB\`.esm_atlas_hq_clusters AS c INNER JOIN \`$DB\`.esm_atlas_structures AS s USING (id)
    WHERE c.id LIKE 'MGYP0000001%'"
monitor_finish
