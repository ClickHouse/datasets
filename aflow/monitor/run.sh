#!/usr/bin/env bash
# runner: inline
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init

# 2,981,853 entries on AFLUX on 2026-11-29.
assert_min_rows aflow_entries 2900000
assert_query "auid is unique (counted FINAL, the table is a ReplacingMergeTree)" "
    SELECT (SELECT count() FROM \`$DB\`.aflow_entries FINAL) = (SELECT uniqExact(auid) FROM \`$DB\`.aflow_entries)"
# Against the source's own count, taken when the build started.
assert_query "the table holds what the last build fetched" "
    SELECT (SELECT countIf(swapped = 1) FROM \`$DB\`.aflow_slices) > 0
       AND (SELECT count() FROM \`$DB\`.aflow_entries FINAL) =
           (SELECT argMax(rows, loaded_at) FROM \`$DB\`.aflow_slices WHERE swapped = 1)"
assert_query "the last build reached the AFLUX total" "
    SELECT count() > 0 AND argMax(rows, loaded_at) >= 0.999 * argMax(source_total, loaded_at)
    FROM \`$DB\`.aflow_slices WHERE swapped = 1"
assert_query "all 256 hash slices are present" "
    SELECT uniqExact(substring(auid, 7, 2)) = 256 FROM \`$DB\`.aflow_entries"
assert_query "every catalog is present" "
    SELECT hasAll(groupUniqArray(catalog), ['ICSD', 'LIB1', 'LIB2', 'LIB3']) FROM \`$DB\`.aflow_entries"
assert_query "every entry parsed: auid, compound, species, positions" "
    SELECT countIf(NOT match(auid, '^aflow:[0-9a-f]{16}\$') OR compound = '' OR length(species) != nspecies
                   OR length(positions_fractional) != natoms) = 0
    FROM \`$DB\`.aflow_entries"
assert_query "the ICSD catalog holds about 60 thousand experimental structures" "
    SELECT countIf(catalog = 'ICSD') BETWEEN 55000 AND 80000 FROM \`$DB\`.aflow_entries"
assert_query "band gaps are physical" "
    SELECT countIf(egap < 0 OR egap > 25) = 0 FROM \`$DB\`.aflow_entries"
monitor_finish
