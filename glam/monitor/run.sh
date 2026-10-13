#!/usr/bin/env bash
# runner: inline
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
assert_min_rows glam_metrics 1000
assert_min_rows glam_requests 50

# The central check. glam_requests records what GLAM returned for every metric asked, so this
# reconciliation is what makes silent loss impossible to miss - and it has caught it twice here,
# first when client_agg_type was missing from the sort key (716 of 1,879 rows collapsed) and
# again when version was (3 more).
assert_query "the table holds exactly what the ledger says GLAM returned" "
    SELECT (SELECT count() FROM \`$DB\`.glam_metrics)
         = (SELECT sum(rows_loaded) FROM \`$DB\`.glam_requests FINAL)"
assert_query "the sort key identifies a row uniquely" "
    SELECT count() = uniqExact((product, channel, metric, metric_key, os, ping_type,
                                client_agg_type, build_id, version))
    FROM \`$DB\`.glam_metrics"

assert_query "both products are present" "
    SELECT uniqExact(product) = 2 FROM \`$DB\`.glam_metrics"
assert_query "channels are the three Firefox ships" "
    SELECT countIf(channel NOT IN ('nightly','beta','release')) = 0 FROM \`$DB\`.glam_requests FINAL"
# GLAM serves no baseline aggregates - verified directly, every baseline query returns nothing.
assert_query "ping_type is metrics throughout" "
    SELECT countIf(ping_type != 'metrics') = 0 FROM \`$DB\`.glam_metrics"

assert_query "histogram buckets and values line up" "
    SELECT countIf(length(histogram.bucket) != length(histogram.density)) = 0
       AND countIf(length(non_norm_histogram.bucket) != length(non_norm_histogram.count)) = 0
    FROM \`$DB\`.glam_metrics"
# This caught the histograms being dropped on insert entirely. A Nested column declared through
# ATTACH stays one Array(Tuple(...)) rather than flattening into subcolumns, so the "histogram.
# bucket" field names JSONEachRow was given matched nothing and were skipped without complaint -
# every row arrived with an empty distribution while every count still reconciled.
assert_query "every row carries a distribution" "
    SELECT countIf(length(histogram.bucket) = 0) = 0 FROM \`$DB\`.glam_metrics"
# A normalised histogram is a distribution: its densities sum to 1. Measured at 0.9996 across a
# full metric, so the tolerance is for rounding, not for structural loss.
assert_query "normalised densities sum to one" "
    SELECT countIf(abs(arraySum(histogram.density) - 1) > 0.02) / count() < 0.02
    FROM \`$DB\`.glam_metrics WHERE length(histogram.density) > 0"
# Numeric buckets must be in numeric order; lexical order would make the array a bag. Categorical
# buckets ('always', 'never') are exempt, which is why this filters to the parseable ones.
assert_query "numeric buckets ascend" "
    SELECT countIf(arraySort(b) != b) = 0 FROM (
        SELECT arrayMap(x -> toFloat64OrNull(x), histogram.bucket) AS b
        FROM \`$DB\`.glam_metrics
        WHERE NOT has(arrayMap(x -> isNull(toFloat64OrNull(x)), histogram.bucket), 1))"
assert_query "percentiles ascend where present" "
    SELECT countIf(p50 > p75 OR p75 > p95 OR p95 > p99) = 0
    FROM \`$DB\`.glam_metrics WHERE p50 IS NOT NULL AND p99 IS NOT NULL"
assert_query "builds look like YYYYMMDDHH" "
    SELECT countIf(NOT match(build_id, '^[0-9]{10}$')) / count() < 0.01 FROM \`$DB\`.glam_metrics"
# Most metrics have no GLAM aggregate at all; recording that is what keeps reruns cheap.
assert_query "the ledger records the empty answers too" "
    SELECT countIf(rows_loaded = 0) > 0 FROM \`$DB\`.glam_requests FINAL"
monitor_finish
