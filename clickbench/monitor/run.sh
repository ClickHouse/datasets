#!/usr/bin/env bash
# runner: inline
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init

T="\`$DB\`.clickbench_results"
assert_min_rows clickbench_results 50000
assert_unique clickbench_results source
assert_query "a result has 43 queries of three runs, and a failed run has an error instead" "
    SELECT countIf(NOT if(error = '', length(result) = 43 AND arrayAll(x -> length(x) = 3, result), empty(result))) = 0 FROM $T"
assert_query "every file is in a dated directory, from 2013 on" "
    SELECT min(file_date) = '2013-09-23' AND max(file_date) <= today() + 1 FROM $T"
# ClickHouse Cloud is measured every day.
assert_query "the newest result is less than four days old" "SELECT max(file_date) >= today() - 4 FROM $T"
assert_query "over 250 systems, and at least 95% of the results with a load time and a data size" "
    SELECT uniqExact(directory) > 250 AND countIf(load_time IS NOT NULL AND data_size > 0) >= 0.95 * count() FROM $T"
monitor_finish
