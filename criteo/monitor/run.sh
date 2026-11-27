#!/usr/bin/env bash
# runner: inline
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
assert_query "all 24 days, 2015-02-15 .. 2015-03-10, are loaded" \
    "SELECT uniqExact(date) = 24 AND min(date) = '2015-02-15' AND max(date) = '2015-03-10' FROM \`$DB\`.criteo"
# The published total of the 1 TB release; the loader checks each day against its Parquet footers.
assert_query "4,373,472,329 rows, the size of the release" "SELECT count() = 4373472329 FROM \`$DB\`.criteo"
assert_query "every label is 0 or 1" "SELECT countIf(clicked > 1) = 0 FROM \`$DB\`.criteo"
assert_query "click-through rate is plausible (2..5%)" "SELECT avg(clicked) BETWEEN 0.02 AND 0.05 FROM \`$DB\`.criteo"
assert_query "missing values are NULL, not 0" "SELECT countIf(int1 IS NULL) > 0 FROM \`$DB\`.criteo WHERE date = '2015-02-15'"
monitor_finish
