#!/usr/bin/env bash
# runner: inline
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
assert_min_rows mongodb_samples 400000
assert_query "all seven sample databases are present" "
    SELECT uniqExact(database) >= 7 FROM \`$DB\`.mongodb_samples"
assert_query "every document has an _id" "
    SELECT countIf(data.\`_id\` IS NULL) = 0 FROM \`$DB\`.mongodb_samples"
assert_query "the movie catalogue is there" "
    SELECT count() > 20000 FROM \`$DB\`.mongodb_samples WHERE collection = 'movies'"
monitor_finish
