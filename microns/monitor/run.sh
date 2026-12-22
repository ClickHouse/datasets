#!/usr/bin/env bash
# runner: inline
# timeout: 30m
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init

# Frozen releases: the counts are the source's own, and anything else is a broken load.
rows() { assert_query "$1 has exactly $2 rows" "SELECT count() = $2 FROM \`$DB\`.$1"; }
rows microns_synapses 337312429
rows microns_connections 303245723
rows microns_units 104171
rows microns_unit_responses 104171
rows microns_stimulus 75000
rows microns_skeletons 76980
rows microns_skeleton_nodes 135827393
rows microns_volume_synapses 140311510
assert_min_rows microns_nuclei 144120
assert_min_rows microns_coregistration 200
# The source leaves out of the graph the synapses of a segment onto itself, 4,787,994 of them.
assert_query "the connection graph adds up to the synapses between different segments" "
    SELECT (SELECT sum(synapses) FROM \`$DB\`.microns_connections) = (SELECT countIf(pre_root_id != post_root_id) FROM \`$DB\`.microns_synapses)"
assert_query "every unit has a response to every frame" "
    SELECT min(length(responses)) = 75000 AND max(length(responses)) = 75000 FROM \`$DB\`.microns_unit_responses"
assert_query "the V1 column's cells are labeled" "SELECT countIf(column_class != '') = 2202 FROM \`$DB\`.microns_nuclei"
monitor_finish
