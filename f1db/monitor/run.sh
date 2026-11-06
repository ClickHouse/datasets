#!/usr/bin/env bash
# runner: inline
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init

assert_min_rows f1db_races 1100
assert_min_rows f1db_race_results 27000
assert_min_rows f1db_qualifying_results 26000
assert_min_rows f1db_drivers 900
assert_min_rows f1db_constructors 180
assert_min_rows f1db_circuits 70

# The championship started at Silverstone on 13 May 1950 and has not missed a season since.
assert_query "the record starts in 1950 and reaches this year or last" "
    SELECT min(year) = 1950 AND max(year) >= toYear(today()) - 1 FROM \`$DB\`.f1db_races"
assert_query "every season since 1950 is present" "
    SELECT count() = (toYear(today()) - 1950 + 1) OR count() = (toYear(today()) - 1950)
    FROM (SELECT DISTINCT year FROM \`$DB\`.f1db_races)"

# Every result points at a race, a driver and a constructor that exist. A dangling id means the
# release was unpacked half-written, or a table was dropped from f1db_tables and not from here.
assert_query "every result belongs to a race that is loaded" "
    SELECT countIf(r.id = 0) = 0 FROM \`$DB\`.f1db_race_results AS res
    LEFT JOIN \`$DB\`.f1db_races AS r ON r.id = res.race_id"
assert_query "every result names a driver that is loaded" "
    SELECT countIf(d.id = '') = 0 FROM \`$DB\`.f1db_race_results AS res
    LEFT JOIN \`$DB\`.f1db_drivers AS d ON d.id = res.driver_id"

# position_number is null for everything that did not take a classified finish, which is most of
# the difference between the 1950s and now. If it ever stopped being null the DNFs would silently
# become finishers - see the README.
assert_query "unclassified results keep a null position and a reason" "
    SELECT countIf(position_number IS NULL) > 5000
       AND countIf(position_number IS NULL AND position_text = '') = 0
    FROM \`$DB\`.f1db_race_results"
assert_query "somebody finished first in almost every race" "
    SELECT countIf(w = 0) <= 5 FROM
    (SELECT race_id, countIf(position_number = 1) AS w FROM \`$DB\`.f1db_race_results GROUP BY race_id)"
# Pit stops are 1994 onwards; see the README. This is here so the gap stays a known gap rather
# than becoming a surprise in a chart that starts at 1950.
assert_query "pit stops begin in 1994, not at the start of the record" "
    SELECT min(year) = 1994 FROM \`$DB\`.f1db_pit_stops"
assert_query "circuits have usable coordinates" "
    SELECT countIf(latitude NOT BETWEEN -90 AND 90 OR longitude NOT BETWEEN -180 AND 180) = 0
    FROM \`$DB\`.f1db_circuits"

monitor_finish
