#!/usr/bin/env bash
# runner: inline
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
assert_min_rows flickr_photos 217000000
# Every row is geotagged - that is the filter that defines the dataset.
assert_query "coordinates are on Earth" "SELECT max(abs(lat)) <= 90 AND max(abs(lon)) <= 180 FROM \`$DB\`.flickr_photos"
assert_query "no row is missing its position" "SELECT count() = 0 FROM \`$DB\`.flickr_photos WHERE lat = 0 AND lon = 0"
# Flickr licence codes run 0-10; anything else means the column moved.
assert_query "licence codes are in range" "SELECT max(license) <= 10 FROM \`$DB\`.flickr_photos"
monitor_finish
