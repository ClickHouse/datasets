#!/usr/bin/env bash
# runner: inline
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
assert_min_rows movebank_events 10000000
assert_min_rows movebank_studies 400
assert_query "every event belongs to a known package" "
    SELECT count() = 0 FROM \`$DB\`.movebank_events
    WHERE study_id NOT IN (SELECT study_id FROM \`$DB\`.movebank_studies)"
assert_query "every package is openly licensed" "
    SELECT count() = 0 FROM \`$DB\`.movebank_studies WHERE license NOT ILIKE 'CC%'"
assert_query "coordinates are inside the Mercator range" "
    SELECT count() = 0 FROM \`$DB\`.movebank_events
    WHERE lat <= -85.0511 OR lat >= 85.0511 OR lon < -180 OR lon > 180"
assert_query "timestamps are plausible" "
    SELECT countIf(time < '1990-01-01' OR time > now()) / count() < 0.01 FROM \`$DB\`.movebank_events"
monitor_finish
