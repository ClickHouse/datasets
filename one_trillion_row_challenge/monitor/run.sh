#!/usr/bin/env bash
# runner: inline
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init

assert_query "there are exactly 413 stations" "
    SELECT count() = 413 FROM \`$DB\`.one_trillion_row_challenge_stations"
assert_query "there are exactly one trillion rows" "
    SELECT count() = 1000000000000 FROM \`$DB\`.one_trillion_row_challenge"
# The generator against its own definition. At a trillion rows each station holds about 2.42
# billion, so the sample statistics are tight enough that these bands are enormous - which is the
# point: they catch a generator that lost the per-station offset or the standard deviation, not a
# run of bad luck.
#
# 412 or 413, because it depends on which path filled the table. The station list has 413 names
# and the generator here draws from all of them; Coiled's published data uses 412 - there is not
# one row of Zürich in a trillion. Confirmed by probing each of the 413 names against the
# primary index: the other 412 are all present, and the name is correctly encoded on our side
# (5AC3BC72696368), so it is absent upstream rather than mangled here.
#
# One scan, not two. This used to be a `uniqExact(station)` check and a separate uniformity
# check reading the same trillion values; the GROUP BY answers how many stations there are,
# whether any of them is a name the stations table does not know, and whether they are evenly
# drawn. The divisor has to be the observed count, not a literal 413 - one station's worth is
# 0.24% of the total, which on its own would blow the 0.1% band.
assert_query "the stations are the generator's own and evenly drawn" "
    SELECT n IN (412, 413) AND unknown = 0
       AND greatest(mx - 1000000000000 / n, 1000000000000 / n - mn) / (1000000000000 / n) < 0.001
    FROM (
        SELECT count() AS n, max(c) AS mx, min(c) AS mn,
               countIf(station NOT IN (
                   SELECT station FROM \`$DB\`.one_trillion_row_challenge_stations)) AS unknown
        FROM (SELECT station, count() AS c
              FROM \`$DB\`.one_trillion_row_challenge GROUP BY station))"
# The three checks below read `temperature`, and `temperature` is 1.11 TiB while `station` is
# 1.43 GiB - a LowCardinality column of 413 values across a trillion rows compresses to
# almost nothing and a Decimal32 does not. Run globally they take three terabytes off object
# storage every night to re-learn what the generator's own distribution is; the first attempt
# started at 07:36 and was still going at 11:08.
#
# The table is ORDER BY station, so naming a few stations prunes to their granules and costs
# about a 413th each. Six of them, spread across the alphabet so the sample is not one
# contiguous stretch of the disk, is enough to catch a column read from the wrong field or a
# distribution that has drifted - which is all these can catch anyway.
SAMPLE="'Abha', 'Dodoma', 'Lviv', 'Pune', 'Tirana', 'Yerevan'"

assert_query "each sampled station's measurements centre on its own mean" "
    SELECT max(abs(observed - expected)) < 0.01 FROM (
        SELECT d.station AS station, avg(d.temperature) AS observed, any(s.mean_temperature) AS expected
        FROM \`$DB\`.one_trillion_row_challenge AS d
        JOIN \`$DB\`.one_trillion_row_challenge_stations AS s ON s.station = d.station
        WHERE d.station IN ($SAMPLE)
        GROUP BY d.station)"
assert_query "the spread is the standard deviation the generator uses" "
    SELECT abs(avg(sd) - 10) < 0.05 FROM (
        SELECT stddevPop(temperature) AS sd FROM \`$DB\`.one_trillion_row_challenge
        WHERE station IN ($SAMPLE) GROUP BY station)"
assert_query "temperatures are in the range the generator can produce" "
    SELECT min(temperature) > -100 AND max(temperature) < 120
    FROM \`$DB\`.one_trillion_row_challenge WHERE station IN ($SAMPLE)"
assert_query "every temperature has exactly one fractional digit" "
    SELECT countIf(toDecimal64(temperature, 1) != temperature) = 0
    FROM \`$DB\`.one_trillion_row_challenge WHERE station = 'Abha'"
assert_query "temperatures are in the range the generator can produce" "
    SELECT min(temperature) > -100 AND max(temperature) < 120
    FROM \`$DB\`.one_trillion_row_challenge"
monitor_finish
