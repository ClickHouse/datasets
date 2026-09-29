#!/usr/bin/env bash
# runner: inline
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
assert_min_rows jpl_horizons_spacecraft 250
assert_min_rows jpl_horizons_vectors 1000000
assert_fresh jpl_horizons_vectors retrieved_at '3 DAY'
assert_query "Voyager 1 is where Voyager 1 is" "
    SELECT round(sqrt(x*x + y*y + z*z) / 1.495978707e8) BETWEEN 150 AND 200
    FROM \`$DB\`.jpl_horizons_vectors WHERE spkid = -31 ORDER BY time DESC LIMIT 1"
assert_query "every position names a spacecraft we know" "
    SELECT countIf(spkid NOT IN (SELECT spkid FROM \`$DB\`.jpl_horizons_spacecraft)) = 0
    FROM \`$DB\`.jpl_horizons_vectors"
assert_query "no position falls outside its spacecraft's window" "
    SELECT count() = 0 FROM \`$DB\`.jpl_horizons_vectors AS v
    INNER JOIN \`$DB\`.jpl_horizons_spacecraft AS s USING (spkid)
    WHERE v.time < s.ephem_start - INTERVAL 2 DAY OR v.time > s.ephem_stop + INTERVAL 2 DAY"
# Predictions are deliberately excluded, so nothing may be dated after the load.
assert_query "no position is in the future" "
    SELECT max(time) < now() + INTERVAL 2 DAY FROM \`$DB\`.jpl_horizons_vectors"
# Nothing tracked has ever gone faster than about 200 km/s (Parker Solar Probe at perihelion), and
# a zero position would mean a parse that silently produced nothing.
assert_query "speeds are physical" "
    SELECT max(sqrt(vx*vx + vy*vy + vz*vz)) < 250 FROM \`$DB\`.jpl_horizons_vectors"
assert_query "no position sits at the origin" "
    SELECT countIf(x = 0 AND y = 0 AND z = 0) = 0 FROM \`$DB\`.jpl_horizons_vectors"
assert_query "the sample is daily" "
    SELECT count() = 0 FROM (
        SELECT spkid, count() AS n, dateDiff('day', min(time), max(time)) + 1 AS span
        FROM \`$DB\`.jpl_horizons_vectors GROUP BY spkid HAVING n > span + 2)"
monitor_finish
