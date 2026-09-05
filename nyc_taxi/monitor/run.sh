#!/usr/bin/env bash
# runner: inline
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
assert_min_rows nyc_taxi_trips 1300000000
assert_query "taxi zones loaded" "SELECT count() >= 263 FROM \`$DB\`.nyc_taxi_zones"
for k in yellow green fhvhv; do
    assert_query "nyc_taxi_$k is at most 4 months old" "SELECT max(pickup_datetime) >= now() - INTERVAL 4 MONTH FROM \`$DB\`.nyc_taxi_$k"
    assert_query "nyc_taxi_$k has no missing months" "SELECT uniqExact(toYYYYMM(pickup_datetime)) = dateDiff('month', min(pickup_datetime), max(pickup_datetime)) + 1 FROM \`$DB\`.nyc_taxi_$k"
done
monitor_finish
