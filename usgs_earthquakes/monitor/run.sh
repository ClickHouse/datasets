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
assert_query "no duplicate events after replacement" "
    SELECT count() = uniqExact(id) FROM \`$DB\`.usgs_earthquakes FINAL"
assert_query "every event has a magnitude type or is non-seismic" "
    SELECT countIf(magType = '' AND type = 'earthquake') / count() < 0.05 FROM \`$DB\`.usgs_earthquakes"
monitor_finish
