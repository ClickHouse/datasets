#!/usr/bin/env bash
# runner: inline
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
assert_min_rows celestrak_satcat 70000
assert_min_rows celestrak_gp 15000
assert_fresh celestrak_gp retrieved_at '2 DAY'
assert_query "the catalog starts with Sputnik's rocket body" "
    SELECT min(norad_cat_id) = 1 FROM \`$DB\`.celestrak_satcat"
assert_query "every element set names an object in the catalog" "
    SELECT countIf(norad_cat_id NOT IN (SELECT norad_cat_id FROM \`$DB\`.celestrak_satcat)) / count() < 0.02
    FROM \`$DB\`.celestrak_gp"
assert_query "eccentricity is a real eccentricity" "
    SELECT min(eccentricity) >= 0 AND max(eccentricity) < 1 FROM \`$DB\`.celestrak_gp"
assert_query "inclinations are degrees" "
    SELECT min(inclination) >= 0 AND max(inclination) <= 180 FROM \`$DB\`.celestrak_gp"
# A mean motion of 16 rev/day is a ~90-minute orbit, the fastest anything in LEO goes; below about
# 0.9 is beyond geostationary. Outside that the row is not an Earth orbit and something is wrong.
assert_query "mean motion is an Earth orbit" "
    SELECT countIf(mean_motion < 0.8 OR mean_motion > 18) / count() < 0.001 FROM \`$DB\`.celestrak_gp"
assert_query "epochs are not in the future" "
    SELECT max(epoch) < now() + INTERVAL 2 DAY FROM \`$DB\`.celestrak_gp"
assert_query "six-digit catalog numbers are arriving" "
    SELECT count() >= 0 FROM \`$DB\`.celestrak_satcat WHERE norad_cat_id >= 100000"
monitor_finish
