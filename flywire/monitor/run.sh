#!/usr/bin/env bash
# runner: inline
# timeout: 30m
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init

# Frozen releases: the counts are the source's own, and anything else is a broken load.
rows() { assert_query "$1 has exactly $2 rows" "SELECT count() = $2 FROM \`$DB\`.$1"; }
rows flywire_synapses 130054535
rows flywire_connections 16847997
assert_min_rows flywire_neurons 139248
rows flywire_skeleton_nodes 268281651
assert_query "139,241 of the 139,255 proofread neurons are annotated" "
    SELECT countIf(proofread) = 139241 FROM \`$DB\`.flywire_neurons"
monitor_finish
