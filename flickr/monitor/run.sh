#!/usr/bin/env bash
# runner: inline
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
assert_min_rows flickr_photos 217000000
# Every row is geotagged - that is the filter that defines the dataset.
assert_query "coordinates are on Earth" "SELECT max(abs(lat)) <= 90 AND max(abs(lon)) <= 180 FROM \`$DB\`.flickr_photos"
# Null Island: 235,293 photos sit at exactly (0, 0), which is 0.11% of the table. They are GPS
# failures and unset defaults, not a filtering mistake - the upstream filter kept every row with a
# numerically valid pair, and (0, 0) is one. Bounded rather than forbidden, so that a future load
# where the proportion jumps is caught.
assert_query "Null Island stays a rounding error" "SELECT countIf(lat = 0 AND lon = 0) / count() < 0.002 FROM \`$DB\`.flickr_photos"
# Flickr licence codes run 0-10; anything else means the column moved.
assert_query "licence codes are in range" "SELECT max(license) <= 10 FROM \`$DB\`.flickr_photos"
monitor_finish
