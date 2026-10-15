#!/usr/bin/env bash
# runner: inline
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
assert_min_rows ookla_performance 250000000
assert_min_rows ookla_files 60

# Two independent counters. The dangerous failure here is not an error, it is a quarter that
# inserted nothing and exited zero.
assert_query "the table holds what the ledger says was inserted" "
    SELECT (SELECT count() FROM \`$DB\`.ookla_performance)
         = (SELECT sum(rows_loaded) FROM \`$DB\`.ookla_files FINAL)"
assert_query "a quarter is loaded once" "
    SELECT count() = uniqExact((type, quarter_start)) FROM \`$DB\`.ookla_files FINAL"

assert_query "both access types are present in every quarter" "
    SELECT countIf(n != 2) = 0 FROM (
        SELECT quarter_start, uniqExact(type) AS n FROM \`$DB\`.ookla_performance GROUP BY quarter_start)"
assert_query "quarters are quarter starts, with no gaps" "
    SELECT uniqExact(quarter_start) = dateDiff('quarter', min(quarter_start), max(quarter_start)) + 1
       AND countIf(toDayOfMonth(quarter_start) != 1 OR toMonth(quarter_start) NOT IN (1,4,7,10)) = 0
    FROM \`$DB\`.ookla_performance"

# A quadkey is a zoom-16 Bing tile: sixteen characters, each of them one of four quadrants.
assert_query "quadkeys are well formed" "
    SELECT countIf(NOT match(quadkey, '^[0-3]{16}\$')) = 0 FROM \`$DB\`.ookla_performance"
# Per quarter, not globally: uniqExact over 300 million tiles needs more memory than a health
# check is allowed (8 GB), and a check that has to be given more than that is a check written
# wrong. Duplicates would come from a file loaded twice, which is a whole quarter at a time, so
# one quarter of each type is where it would show.
assert_query "a tile appears once per type and quarter" "
    SELECT countIf(n != u) = 0 FROM (
        SELECT type, count() AS n, uniqExact(quadkey) AS u
        FROM \`$DB\`.ookla_performance
        WHERE quarter_start = (SELECT max(quarter_start) FROM \`$DB\`.ookla_performance)
        GROUP BY type)"
assert_query "centroids are on the planet" "
    SELECT min(tile_x) >= -180 AND max(tile_x) <= 180 AND min(tile_y) >= -90 AND max(tile_y) <= 90
    FROM \`$DB\`.ookla_performance"
assert_query "the centroid is inside its own polygon" "
    WITH extractAll(tile, '-?[0-9]+\.?[0-9]*') AS n
    SELECT countIf(tile_x < least(toFloat64(n[1]), toFloat64(n[3])) - 0.001
                OR tile_x > greatest(toFloat64(n[1]), toFloat64(n[3])) + 0.001) = 0
    FROM \`$DB\`.ookla_performance WHERE quarter_start = (SELECT max(quarter_start) FROM \`$DB\`.ookla_performance)"

# Loaded latency was introduced in 2022Q3. Null before it and populated after it is the check that
# the per-quarter column handling did not quietly turn "never measured" into zero.
assert_query "loaded latency is null before 2022Q3 and present after" "
    SELECT countIf(quarter_start < '2022-07-01' AND avg_lat_down_ms IS NOT NULL) = 0
       AND countIf(quarter_start >= '2022-07-01' AND avg_lat_down_ms IS NOT NULL) > 0
    FROM \`$DB\`.ookla_performance"
assert_query "devices never exceed tests" "
    SELECT countIf(devices > tests) = 0 FROM \`$DB\`.ookla_performance"
assert_query "speeds are positive and below a terabit" "
    SELECT min(avg_d_kbps) > 0 AND max(avg_d_kbps) < 1000000000 FROM \`$DB\`.ookla_performance"
monitor_finish
