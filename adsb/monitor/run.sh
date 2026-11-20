#!/usr/bin/env bash
# runner: inline
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
# The import brings 159,063,506,242 rows; the update path adds to that, so this is a floor and
# not an equality.
assert_min_rows planes 159000000000
assert_min_rows planes_sample10 15800000000
assert_min_rows planes_sample100 1580000000
# airplanes.live must never appear: we are not allowed to offer bulk access to it. The enum still
# carries the value, so this is the check that it stays unused rather than a type guarantee.
assert_query "airplanes.live is excluded" "SELECT count() = 0 FROM \`$DB\`.planes WHERE data_source = 'airplanes.live'"
assert_query "airplanes.live is excluded from sample10" "SELECT count() = 0 FROM \`$DB\`.planes_sample10 WHERE data_source = 'airplanes.live'"
assert_query "airplanes.live is excluded from sample100" "SELECT count() = 0 FROM \`$DB\`.planes_sample100 WHERE data_source = 'airplanes.live'"
# The three remaining feeds should all be there.
assert_query "all three feeds are present" "SELECT count() = 3 FROM (SELECT DISTINCT data_source FROM \`$DB\`.planes)"
# Sampling ratios, loosely: the samples are the upstream ones, drawn before our filter, so they
# are 10% and 1% of the same population and should stay close to that against the full table.
assert_query "sample10 is about a tenth of the table" "SELECT abs((SELECT count() FROM \`$DB\`.planes_sample10) / (SELECT count() FROM \`$DB\`.planes) - 0.1) < 0.01"
assert_query "sample100 is about a hundredth of the table" "SELECT abs((SELECT count() FROM \`$DB\`.planes_sample100) / (SELECT count() FROM \`$DB\`.planes) - 0.01) < 0.002"
# Freshness, from the incremental path rather than the import.
assert_query "adsb.lol data is at most 4 days old" "SELECT max(date) >= today() - 4 FROM \`$DB\`.planes WHERE data_source = 'adsb.lol'"
assert_query "recent days have > 10 M positions" "SELECT min(c) > 10000000 FROM (SELECT date, count() AS c FROM \`$DB\`.planes WHERE data_source = 'adsb.lol' AND date >= today() - 10 AND date <= today() - 4 GROUP BY date)"
monitor_finish
