#!/usr/bin/env bash
# runner: inline
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
# 1,298,979,494 is what the archive holds, not a round number rounded down. The figure quoted
# for this dataset is usually 1.31 billion, and the gap is not loss: the insert read and wrote
# the same count, 1298979494 both sides, with nothing skipped, even though it ran with
# input_format_allow_errors_ratio set. Checked in query_log rather than assumed, because that
# setting is exactly how a load loses a million rows and still exits zero.
assert_min_rows nyc_taxi_trips 1298000000
assert_query "taxi zones loaded" "SELECT count() >= 263 FROM \`$DB\`.nyc_taxi_zones"
for k in yellow green fhvhv; do
    assert_query "nyc_taxi_$k is at most 4 months old" "SELECT max(pickup_datetime) >= now() - INTERVAL 4 MONTH FROM \`$DB\`.nyc_taxi_$k"
    assert_query "nyc_taxi_$k has no missing months" "SELECT uniqExact(toYYYYMM(pickup_datetime)) = dateDiff('month', min(pickup_datetime), max(pickup_datetime)) + 1 FROM \`$DB\`.nyc_taxi_$k"
done
monitor_finish
