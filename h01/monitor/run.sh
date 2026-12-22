#!/usr/bin/env bash
# runner: inline
# timeout: 30m
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init

# Frozen releases: the counts are the source's own, and anything else is a broken load.
rows() { assert_query "$1 has exactly $2 rows" "SELECT count() = $2 FROM \`$DB\`.$1"; }
rows h01_synapses 166216068
rows h01_segments 777154918
assert_min_rows h01_somas 49379
assert_query "all 201 object files are loaded, once each" "
    SELECT count() = 201 AND uniqExact(path) = 201 FROM \`$DB\`.h01_files"
assert_query "h01_objects holds what the ledger says" "
    SELECT (SELECT count() FROM \`$DB\`.h01_objects) = (SELECT sum(rows) FROM \`$DB\`.h01_files)"
monitor_finish
