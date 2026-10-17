#!/usr/bin/env bash
# runner: inline
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init

# Exactly a billion. The name of the dataset is a specification, and "about a billion" would make
# every published timing incomparable with everyone else's.
assert_query "there are exactly one billion rows" "
    SELECT count() = 1000000000 FROM \`$DB\`.one_billion_row_challenge"
assert_query "there are exactly 413 stations" "
    SELECT count() = 413 FROM \`$DB\`.one_billion_row_challenge_stations"
assert_query "every station in the data is one of the 413" "
    SELECT uniqExact(station) = 413
       AND countIf(station NOT IN (SELECT station FROM \`$DB\`.one_billion_row_challenge_stations)) = 0
    FROM \`$DB\`.one_billion_row_challenge"

# The generator, checked against its own definition. A station is drawn uniformly from 413, so each
# should hold about 1/413 of a billion - 2,421,308 rows. Five sigma on a binomial that size is
# about 7,800, so a 1% band is enormously wide and still catches a draw that is not uniform.
assert_query "stations are drawn uniformly" "
    SELECT max(abs(c - 1000000000 / 413)) / (1000000000 / 413) < 0.01
    FROM (SELECT station, count() AS c FROM \`$DB\`.one_billion_row_challenge GROUP BY station)"

# And the temperatures are Gaussian around each station's own mean with sigma 10. With 2.4 million
# draws per station the sample mean is within 0.02 of the true mean at five sigma, so 0.1 is a wide
# band that still catches a generator that lost the per-station offset - which is the one mistake
# that would otherwise produce a perfectly plausible-looking table.
assert_query "each station's measurements centre on its own mean" "
    SELECT max(abs(observed - expected)) < 0.1 FROM (
        SELECT d.station AS station, avg(d.temperature) AS observed, any(s.mean_temperature) AS expected
        FROM \`$DB\`.one_billion_row_challenge AS d
        JOIN \`$DB\`.one_billion_row_challenge_stations AS s ON s.station = d.station
        GROUP BY d.station)"
assert_query "the spread is the standard deviation the generator uses" "
    SELECT abs(avg(sd) - 10) < 0.05 FROM (
        SELECT stddevPop(temperature) AS sd FROM \`$DB\`.one_billion_row_challenge GROUP BY station)"

# One fractional digit, which is the format the challenge defines and the reason Decimal32(1) is
# the right type. A value with more precision than that would mean the rounding was dropped.
assert_query "every temperature has exactly one fractional digit" "
    SELECT countIf(toDecimal64(temperature, 1) != temperature) = 0
    FROM \`$DB\`.one_billion_row_challenge"
# Five sigma either side of the extreme station means is -64.4 to 80.5; nothing should be outside
# a band twice that, and a value outside it would mean the sigma or the mean had gone wrong.
assert_query "temperatures are in the range the generator can produce" "
    SELECT min(temperature) > -100 AND max(temperature) < 120
    FROM \`$DB\`.one_billion_row_challenge"
monitor_finish
