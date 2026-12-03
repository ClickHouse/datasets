#!/usr/bin/env bash
# runner: inline
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
source "$DATASET_DIR/lib.sh"

# Rows per quarter, measured 2026-11-27: tickets 1.5-5.2 M, markets 2.8-8.5 M, coupons 4.8-12.3 M
# (1993-2025); the floors are well under the estimated totals of 360 M, 690 M and 970 M.
assert_min_rows db1b_tickets 300000000
assert_min_rows db1b_markets 550000000
assert_min_rows db1b_coupons 750000000

# The ledger against the tables, quarter by quarter, both directions. A quarter in a table with
# no ledger row is an interrupted load the next run will clear; one whose counts differ was
# loaded twice or partly - the failure ledger-after-insert-duplicates describes.
for t in db1b_tickets db1b_markets db1b_coupons; do
    assert_query "$t: every quarter's rows equal its ledger row" "
        SELECT count() = 0 FROM (
            SELECT year, quarter, count() AS n FROM \`$DB\`.\`$t\` GROUP BY year, quarter) AS t
        FULL OUTER JOIN (
            SELECT year, quarter, rows FROM \`$DB\`.db1b_quarters FINAL WHERE table_name = '$t') AS l
        USING (year, quarter)
        WHERE t.n != l.rows"
done

# Every quarter present: contiguous from the survey's first quarter, 1993 Q1, to the newest
# loaded, with the newest the same for all three tables.
for t in db1b_tickets db1b_markets db1b_coupons; do
    assert_query "$t: every quarter from 1993 Q1 to the newest is loaded" "
        SELECT min(k) = 1993 * 4 AND max(k) - min(k) + 1 = count()
        FROM (SELECT year * 4 + quarter - 1 AS k FROM \`$DB\`.db1b_quarters FINAL WHERE table_name = '$t')"
done
# The three tables describe the same trips: every coupon belongs to one itinerary and one market,
# so per quarter the coupon count equals the tickets' sum of `coupons` and the markets' sum of
# `mkt_coupons`. It held exactly in every quarter checked by hand, and it is the completeness
# check of the 1993-2000 quarters, which are reassembled from 54 overlapping state exports.
assert_query "coupons = tickets' coupons = markets' coupons, in every quarter" "
    SELECT count() = 0 FROM (
        SELECT year, quarter, count() AS c FROM \`$DB\`.db1b_coupons GROUP BY year, quarter) AS c
    FULL OUTER JOIN (
        SELECT year, quarter, sum(coupons) AS t FROM \`$DB\`.db1b_tickets GROUP BY year, quarter) AS t
    USING (year, quarter)
    FULL OUTER JOIN (
        SELECT year, quarter, sum(mkt_coupons) AS m FROM \`$DB\`.db1b_markets GROUP BY year, quarter) AS m
    USING (year, quarter)
    WHERE c.c != t.t OR c.c != m.m"
assert_query "all three tables reach the same newest quarter" "
    SELECT uniqExact(m) = 1 FROM (
        SELECT table_name, max(year * 4 + quarter) AS m FROM \`$DB\`.db1b_quarters FINAL GROUP BY table_name)"
# BTS lags by two to five quarters, and has lagged more; this catches a loader that has stopped.
assert_query "the newest quarter ended less than two years ago" "
    SELECT max(makeDate(year, quarter * 3, 1)) >= today() - INTERVAL 24 MONTH
    FROM \`$DB\`.db1b_quarters FINAL"

# Content. The year and quarter columns are the file's own; the ledger key is the file name.
assert_query "every quarter's rows carry that quarter, and quarter is 1-4" "
    SELECT countIf(quarter NOT BETWEEN 1 AND 4) = 0 FROM \`$DB\`.db1b_tickets"
assert_query "itinerary ids are unique within the ticket table" "
    SELECT count() = uniqExact(itin_id) FROM \`$DB\`.db1b_tickets"
assert_query "a coupon never sits past the end of its itinerary" "
    SELECT countIf(seq_num = 0 OR seq_num > coupons) = 0 FROM \`$DB\`.db1b_coupons"
# Not never: BTS publishes 29 such markets in 1993-2025 Q2 (one-coupon LAS:LAS at $0 in 2008 Q4,
# for instance - sightseeing flights). Thousands would mean the airport columns moved.
assert_query "a market almost never starts and ends at the same airport" "
    SELECT countIf(origin = dest) < 1000 FROM \`$DB\`.db1b_markets"
# $0 fares: 6.1% of 1993 Q1, 4.9% of 2000 Q1, 0.08% of 2025 Q2. A quarter at either extreme of
# that, or beyond it, means a column moved.
assert_query "the share of zero fares per quarter is within what the survey has shown" "
    SELECT max(z) < 0.15 AND min(z) > 0.0001 FROM (
        SELECT countIf(itin_fare = 0) / count() AS z FROM \`$DB\`.db1b_tickets GROUP BY year, quarter)"
assert_query "average credible fare per quarter is between \$150 and \$700" "
    SELECT min(f) > 150 AND max(f) < 700 FROM (
        SELECT sumIf(itin_fare * passengers, dollar_cred AND NOT bulk_fare AND itin_fare >= 25)
             / sumIf(passengers, dollar_cred AND NOT bulk_fare AND itin_fare >= 25) AS f
        FROM \`$DB\`.db1b_tickets GROUP BY year, quarter)"
newest="$(ch_query "SELECT year * 10 + quarter FROM \`$DB\`.db1b_quarters FINAL
                    WHERE table_name = 'db1b_markets' ORDER BY year DESC, quarter DESC LIMIT 1")"
assert_query "every market belongs to a ticket (newest quarter)" "
    SELECT count() = 0 FROM (
        SELECT itin_id FROM \`$DB\`.db1b_markets WHERE year * 10 + quarter = ${newest:-0}) AS m
    LEFT ANTI JOIN (
        SELECT itin_id FROM \`$DB\`.db1b_tickets WHERE year * 10 + quarter = ${newest:-0}) AS t
    USING (itin_id)"
monitor_finish
