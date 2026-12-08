#!/usr/bin/env bash
# runner: inline
# A static dataset: fifty files that never change. The checks are about completeness and about the
# index - present, phrase-capable and PFOR - because a table without it still answers every query,
# just by reading fifty billion bodies.
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init

assert_min_rows searchbench 1000000000
assert_query "every imported file holds about a billion rows" \
    "SELECT count() = 0 FROM \`$DB\`.searchbench_files FINAL WHERE rows < 999000000"
assert_query "the row count matches the ledger" \
    "SELECT (SELECT count() FROM \`$DB\`.searchbench) = (SELECT sum(rows) FROM \`$DB\`.searchbench_files FINAL)"
assert_query "the text index on Body stores positions and uses PFOR" \
    "SELECT count() = 1 FROM system.data_skipping_indices
     WHERE database = '$DB' AND table = 'searchbench' AND name = 'text_idx' AND type = 'text'
       AND position(type_full, 'support_phrase_search = 1') > 0
       AND position(type_full, 'posting_list_codec = \\'pfor\\'') > 0"
assert_query "all 24 hours of 2025-09-23 are covered once every file is in" \
    "SELECT if((SELECT count() FROM \`$DB\`.searchbench_files FINAL) < 50, 1,
               (SELECT uniqExact(toHour(Timestamp)) FROM \`$DB\`.searchbench) = 24)"
monitor_finish
