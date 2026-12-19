#!/usr/bin/env bash
# runner: inline
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init

# The sum of the Parquet footers at the pinned revision.
assert_min_rows laion_natural 514367913
assert_query "the table holds what the ledger says was loaded" "
    SELECT (SELECT count() FROM \`$DB\`.laion_natural) = (SELECT sum(rows) FROM \`$DB\`.laion_natural_files)"
assert_query "2,298 files from one revision, once each" "
    SELECT count() = 2298 AND uniqExact(path) = 2298 AND uniqExact(revision) = 1 FROM \`$DB\`.laion_natural_files"
assert_query "every embedding has 768 dimensions" "
    SELECT countIf(length(embedding) != 768) = 0 FROM \`$DB\`.laion_natural"
monitor_finish
