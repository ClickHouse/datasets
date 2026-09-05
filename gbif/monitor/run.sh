#!/usr/bin/env bash
# runner: inline
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
assert_min_rows gbif_occurrences 2500000000
assert_query "recent observations present (within 90 days)" "SELECT max(eventdate) >= today() - 90 FROM \`$DB\`.gbif_occurrences"
assert_query "all kingdoms present" "SELECT uniqExact(kingdom) >= 7 FROM \`$DB\`.gbif_occurrences_sample10"
monitor_finish
