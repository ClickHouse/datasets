#!/usr/bin/env bash
# runner: inline
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init

# The three repositories' Parquet footers at the pinned revisions.
assert_min_rows relaion_5b 5346926774
assert_query "each subset has exactly its repository's rows" "
    SELECT groupArray((subset, c)) = [('en', 2097693557), ('multi', 2057910491), ('nolang', 1191322726)]
    FROM (SELECT subset, count() AS c FROM \`$DB\`.relaion_5b GROUP BY subset ORDER BY subset)"
assert_query "the table holds what the ledger says was loaded" "
    SELECT (SELECT count() FROM \`$DB\`.relaion_5b) = (SELECT sum(rows) FROM \`$DB\`.relaion_5b_files)"
assert_query "384 files, 128 from each of three revisions, once each" "
    SELECT count() = 384 AND uniqExact(path) = 384 AND uniqExact(revision) = 3 FROM \`$DB\`.relaion_5b_files"
# research-safe removed everything LAION's detector scored above 0.45.
assert_query "no row above the research-safe NSFW threshold" "SELECT countIf(punsafe > 0.45) = 0 FROM \`$DB\`.relaion_5b"
assert_query "size columns are NULL exactly when the download failed" "
    SELECT countIf((status = 'success') != isNotNull(width)) = 0 FROM \`$DB\`.relaion_5b"
monitor_finish
