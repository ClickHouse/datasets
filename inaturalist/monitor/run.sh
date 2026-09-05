#!/usr/bin/env bash
# runner: inline
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
assert_min_rows inaturalist_observations 200000000
assert_min_rows inaturalist_taxa 1000000
assert_query "observations are at most 60 days old" "SELECT max(observed_on) >= today() - 60 FROM \`$DB\`.inaturalist_observations"
assert_query "most observations have a resolved name" "SELECT avg(name != '') > 0.9 FROM \`$DB\`.inaturalist_observations"
monitor_finish
