#!/usr/bin/env bash
# runner: inline
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init

assert_min_rows asos_observations 1000000000
assert_min_rows asos_stations 3000

# Every observation belongs to a station the station table knows, and every station earned its
# row by contributing observations - the second table is a GROUP BY of the first, so a
# disagreement means one of them was rebuilt without the other.
assert_query "the station table covers every observation" "
    SELECT count() = 0 FROM \`$DB\`.asos_observations
    WHERE station NOT IN (SELECT station FROM \`$DB\`.asos_stations)"
assert_query "the station counts add up to the observations" "
    SELECT (SELECT sum(observations) FROM \`$DB\`.asos_stations)
         = (SELECT count() FROM \`$DB\`.asos_observations)"

# THE TWO UNIT PAIRS MUST AGREE, which is the sharpest check this data allows: tmpf and tmpc are
# the same reading, so if a load ever mixed up columns or shifted them along, this is what
# notices. 1.8 * C + 32 = F, within a rounding step of the source's own one-decimal values.
assert_query "Fahrenheit and Celsius agree" "
    SELECT countIf(abs(tmpf - (tmpc * 1.8 + 32)) > 0.2) / count() < 0.001
    FROM \`$DB\`.asos_observations WHERE tmpf IS NOT NULL AND tmpc IS NOT NULL"
assert_query "inches and millimetres of rain agree" "
    SELECT countIf(abs(p01m - (p01i * 25.4)) > 0.3) / count() < 0.001
    FROM \`$DB\`.asos_observations WHERE p01i IS NOT NULL AND p01m IS NOT NULL"

# Physical plausibility. The record extremes on earth are -89.2 C and 56.7 C; an airfield will
# not see either, but a sensor failing open will.
# A handful of readings are impossible rather than extreme - -572 C, 1400 C, a bearing of 361 -
# and they are in the source, not introduced here: a sensor failing open reports something.
# 701 of 1.77 billion. The threshold is for the shape of a real fault, which would be orders of
# magnitude more, not for a clean sweep that the source cannot give.
assert_query "temperatures are possible" "
    SELECT countIf(tmpc < -90 OR tmpc > 60) / count() < 0.00001
    FROM \`$DB\`.asos_observations WHERE tmpc IS NOT NULL"
assert_query "wind direction is a compass bearing" "
    SELECT countIf(drct < 0 OR drct > 360) / count() < 0.00001
    FROM \`$DB\`.asos_observations WHERE drct IS NOT NULL"
assert_query "a gust is at least the wind it gusted from" "
    SELECT countIf(gust < sknt) / count() < 0.01
    FROM \`$DB\`.asos_observations WHERE gust IS NOT NULL AND sknt IS NOT NULL"
assert_query "dew point does not exceed temperature" "
    SELECT countIf(dwpc > tmpc + 0.5) / count() < 0.01
    FROM \`$DB\`.asos_observations WHERE dwpc IS NOT NULL AND tmpc IS NOT NULL"

# Coverage. The archive begins in 1940 and the mirror is refreshed, so the recent end should be
# within a few months; the middle should be continuous.
assert_query "the record starts in the 1940s" "
    SELECT toYear(min(valid)) <= 1945 FROM \`$DB\`.asos_observations"
assert_query "every year from 1950 is present" "
    SELECT count() = 0 FROM (
        SELECT arrayJoin(range(1950, toYear(today()))) AS y
        WHERE y NOT IN (SELECT DISTINCT toYear(valid) FROM \`$DB\`.asos_observations))"
assert_query "stations are placed on earth" "
    SELECT countIf(abs(latitude) > 90 OR abs(longitude) > 180) = 0 FROM \`$DB\`.asos_stations"

monitor_finish
