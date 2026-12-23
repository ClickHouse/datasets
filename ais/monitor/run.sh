#!/usr/bin/env bash
# runner: inline
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
assert_min_rows ais_positions 18000000000
assert_min_rows ais_vessel_names 3400000000
# Coordinates in range. A Mercator sort key on a bad latitude puts the row in the wrong hemisphere
# rather than failing, so this is the check that would catch a parsing change upstream.
assert_query "coordinates are on Earth" "SELECT max(abs(lat)) <= 90 AND max(abs(lon)) <= 180 FROM \`$DB\`.ais_positions"
# The scan window: aishub starts 2024-03 and should keep moving; nothing should predate 2024.
assert_query "timestamps are plausible" "SELECT min(timestamp) >= '2024-01-01' AND max(timestamp) < now() + INTERVAL 1 DAY FROM \`$DB\`.ais_positions"
monitor_finish
