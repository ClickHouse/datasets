#!/usr/bin/env bash
# runner: inline
# A static dataset: fifty files that never change, so the checks are about completeness and about
# the one thing that would quietly ruin it - a text index that is not there.
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init

assert_min_rows textbench 1000000000
assert_query "every imported file holds about a billion rows" \
    "SELECT count() = 0 FROM \`$DB\`.textbench_files FINAL WHERE rows < 999000000"
assert_query "the row count matches the ledger" \
    "SELECT (SELECT count() FROM \`$DB\`.textbench) = (SELECT sum(rows) FROM \`$DB\`.textbench_files FINAL)"
# Without this the table still answers every query, just by reading 50 billion bodies instead of
# consulting the index - correct, and useless as a search benchmark.
assert_query "the full-text index on Body exists" \
    "SELECT count() = 1 FROM system.data_skipping_indices
     WHERE database = '$DB' AND table = 'textbench' AND name = 'text_idx' AND type = 'text'"
assert_query "all 24 hours of 2025-09-23 are covered once every file is in" \
    "SELECT if((SELECT count() FROM \`$DB\`.textbench_files FINAL) < 50, 1,
               (SELECT uniqExact(toHour(TimestampTime)) FROM \`$DB\`.textbench) = 24)"
monitor_finish
