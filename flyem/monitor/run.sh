#!/usr/bin/env bash
# runner: inline
# timeout: 30m
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init

# Frozen releases: the counts are the source's own, and anything else is a broken load.
rows() { assert_query "$1 has exactly $2 rows" "SELECT count() = $2 FROM \`$DB\`.$1"; }
rows flyem_malecns_neurons 211577
rows flyem_malecns_bodies 88404403
rows flyem_malecns_connections 151856684
rows flyem_malecns_synapses 311833243
rows flyem_malecns_synapse_points 357489383
rows flyem_malecns_tbars 45656140
rows flyem_manc_neurons 102158
rows flyem_manc_synapses 86952391
rows flyem_hemibrain_neurons 93629
rows flyem_hemibrain_synapses 64139744
rows flyem_hemibrain_tbars 9496607
rows flyem_hemibrain_mitochondria 6028264
rows flyem_hemibrain_contacts 10719510
# Two files of the release that must agree: the graph is the synapses, counted by pair.
assert_query "the male CNS graph adds up to its synapses" "
    SELECT (SELECT sum(weight) FROM \`$DB\`.flyem_malecns_connections) = (SELECT count() FROM \`$DB\`.flyem_malecns_synapses)"
monitor_finish
