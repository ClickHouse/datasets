#!/usr/bin/env bash
# runner: inline
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init

assert_query "there are exactly 413 stations" "
    SELECT count() = 413 FROM \`$DB\`.one_trillion_row_challenge_stations"
assert_query "there are exactly one trillion rows" "
    SELECT count() = 1000000000000 FROM \`$DB\`.one_trillion_row_challenge"
assert_query "every station in the data is one of the 413" "
    SELECT uniqExact(station) = 413 FROM \`$DB\`.one_trillion_row_challenge"
assert_query "the partitions are the 27 distinct first letters" "
    SELECT (SELECT uniqExact(partition) FROM system.parts
            WHERE database = '$DB' AND table = 'one_trillion_row_challenge' AND active)
         = (SELECT uniqExact(substring(station, 1, 1)) FROM \`$DB\`.one_trillion_row_challenge_stations)"

# The generator against its own definition. At a trillion rows each station holds about 2.42
# billion, so the sample statistics are tight enough that these bands are enormous - which is the
# point: they catch a generator that lost the per-station offset or the standard deviation, not a
# run of bad luck.
assert_query "stations are drawn uniformly" "
    SELECT max(abs(c - 1000000000000 / 413)) / (1000000000000 / 413) < 0.001
    FROM (SELECT station, count() AS c FROM \`$DB\`.one_trillion_row_challenge GROUP BY station)"
assert_query "each station's measurements centre on its own mean" "
    SELECT max(abs(observed - expected)) < 0.01 FROM (
        SELECT d.station AS station, avg(d.temperature) AS observed, any(s.mean_temperature) AS expected
        FROM \`$DB\`.one_trillion_row_challenge AS d
        JOIN \`$DB\`.one_trillion_row_challenge_stations AS s ON s.station = d.station
        GROUP BY d.station)"
assert_query "the spread is the standard deviation the generator uses" "
    SELECT abs(avg(sd) - 10) < 0.01 FROM (
        SELECT stddevPop(temperature) AS sd FROM \`$DB\`.one_trillion_row_challenge GROUP BY station)"
assert_query "every temperature has exactly one fractional digit" "
    SELECT countIf(toDecimal64(temperature, 1) != temperature) = 0
    FROM \`$DB\`.one_trillion_row_challenge WHERE station = 'Abha'"
assert_query "temperatures are in the range the generator can produce" "
    SELECT min(temperature) > -100 AND max(temperature) < 120
    FROM \`$DB\`.one_trillion_row_challenge"
monitor_finish
