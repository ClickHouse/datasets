#!/usr/bin/env bash
# runner: inline
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init

assert_min_rows go_terms 45000
assert_min_rows go_annotations 5000000
assert_unique go_terms id
# Exactly three live terms have no parent: the roots of the three namespaces.
assert_query "the three roots are the only parentless live terms" "
    SELECT arraySort(groupArray(id)) = ['GO:0003674', 'GO:0005575', 'GO:0008150']
    FROM \`$DB\`.go_terms WHERE NOT is_obsolete AND empty(is_a)"
assert_query "every parent is a term" "
    SELECT countIf(p NOT IN (SELECT id FROM \`$DB\`.go_terms)) = 0 FROM \`$DB\`.go_terms ARRAY JOIN is_a AS p"
assert_query "annotations point at GO terms" "
    SELECT countIf(go_id NOT IN (SELECT id FROM \`$DB\`.go_terms)) / count() < 0.001 FROM \`$DB\`.go_annotations"
assert_query "aspects are P, F and C" "
    SELECT countIf(aspect NOT IN ('P', 'F', 'C')) = 0 FROM \`$DB\`.go_annotations"
# GO releases are irregular: the 2026-08-05 release was still current four months later.
assert_query "the release is recent" "
    SELECT max(date) >= today() - 180 FROM \`$DB\`.go_annotations"
monitor_finish
