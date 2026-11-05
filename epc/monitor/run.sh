#!/usr/bin/env bash
# runner: inline
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init

assert_min_rows epc 15000000

# The geometry is parsed by byte offset out of WKB, which is the one thing in this loader that
# could be wrong without any count noticing. England and Wales run 49.8 to 55.9 north and 6.5
# west to 1.9 east; a shifted offset puts the whole table in the Atlantic or the Indian Ocean.
assert_query "every certificate is in England or Wales" "
    SELECT countIf(lat < 49 OR lat > 56 OR lon < -8 OR lon > 3) = 0 FROM \`$DB\`.epc"
assert_query "the spread looks like two countries, not one city" "
    SELECT max(lat) - min(lat) > 5 AND max(lon) - min(lon) > 6 FROM \`$DB\`.epc"

# Every local authority in England and Wales should be here; there are 331 plus a handful of
# historic and combined codes in the source's own file naming.
assert_query "the authorities are all present" "
    SELECT uniqExact(local_authority) >= 300 FROM \`$DB\`.epc"
assert_query "no authority dominates" "
    SELECT max(c) / sum(c) < 0.05 FROM (SELECT count() AS c FROM \`$DB\`.epc GROUP BY local_authority)"

# Ratings are A to G. The source also writes a literal 'INVALID!' for a few dozen certificates,
# which is kept as published rather than blanked - but it should stay a few dozen.
assert_query "ratings are the A-G scale" "
    SELECT countIf(current_rating NOT IN ('A','B','C','D','E','F','G')) / count() < 0.0001
    FROM \`$DB\`.epc"
assert_query "D is the commonest rating in the English housing stock" "
    SELECT argMax(current_rating, c) = 'D' FROM (
        SELECT current_rating, count() AS c FROM \`$DB\`.epc
        WHERE current_rating IN ('A','B','C','D','E','F','G') GROUP BY current_rating)"
# An assessor's potential is never worse than what is there now; A is best, G worst, so the
# potential letter should sort at or before the current one.
assert_query "potential is never worse than current" "
    SELECT countIf(potential_rating > current_rating) / count() < 0.01
    FROM \`$DB\`.epc
    WHERE current_rating IN ('A','B','C','D','E','F','G')
      AND potential_rating IN ('A','B','C','D','E','F','G')"

# The duplication is a property of the source, not a load error, and it is large enough that it
# must stay documented: a quarter of properties carry more than one certificate.
assert_query "repeated UPRNs are the known minority, not the rule" "
    SELECT countIf(n > 1) / count() BETWEEN 0.05 AND 0.5
    FROM (SELECT uprn, count() AS n FROM \`$DB\`.epc GROUP BY uprn)"

monitor_finish
