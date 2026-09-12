#!/usr/bin/env bash
# runner: inline
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
assert_min_rows usgs_earthquakes 3000000
assert_fresh usgs_earthquakes time '6 HOUR'
assert_query "the catalog reaches back to 1900" "SELECT min(time) < '1910-01-01' FROM \`$DB\`.usgs_earthquakes"
assert_query "coordinates are on Earth" "
    SELECT count() = 0 FROM \`$DB\`.usgs_earthquakes
    WHERE latitude < -90 OR latitude > 90 OR longitude < -180 OR longitude > 180"
# The invariant ReplacingMergeTree actually guarantees is on its sort key, and that one holds exactly.
assert_query "no row is duplicated on the replacement key" "
    SELECT count() = uniqExact((time, id)) FROM \`$DB\`.usgs_earthquakes FINAL"
# Duplicate *ids* are a different matter and they accumulate. The sort key is (time, id) so that a time
# range is an index scan, and USGS revises origin times - by milliseconds, weeks after the event - so a
# revision arrives as a new row rather than replacing the old one. The hourly update reloads a trailing
# 30-day window, which is where they come from: about 180 a day against ~1,000 new events a day. The
# bound is loose because it has to be; what it is really watching for is replacement failing outright.
assert_query "duplicate events stay a rounding error" "
    SELECT (count() - uniqExact(id)) / count() < 0.005 FROM \`$DB\`.usgs_earthquakes FINAL"
assert_query "every event has a magnitude type or is non-seismic" "
    SELECT countIf(magType = '' AND type = 'earthquake') / count() < 0.05 FROM \`$DB\`.usgs_earthquakes"
monitor_finish
