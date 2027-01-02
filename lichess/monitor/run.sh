#!/usr/bin/env bash
# runner: inline
# timeout: 6h
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init

assert_min_rows lichess_games 100000

# The recency checks below follow the data rather than the calendar: the backfill runs for a
# week and for most of it the newest game in the table is years old, so "the last 90 days"
# has to mean the last 90 days that are loaded.
RECENT="started_at > (SELECT max(started_at) FROM \`$DB\`.lichess_games) - INTERVAL 90 DAY"

# Lichess started in 2013 and the table is filled oldest month first, so the first game is
# fixed and the last one moves. During the backfill `max` is simply however far it has got.
# The first file is January 2013 and it opens with 135 games that started on the evening of
# 31 December 2012 and finished after midnight, so that is where the record begins.
assert_query "the record starts at the turn of 2013" "
    SELECT toYYYYMM(min(started_at)) = 201212 FROM \`$DB\`.lichess_games"
assert_query "there are no gaps between the first month and the last" "
    SELECT uniqExact(toYYYYMM(started_at)) = dateDiff('month', min(started_at), max(started_at)) + 1
    FROM \`$DB\`.lichess_games"
# The one check that looks at the calendar. Everything else here follows the data, so a table that
# stopped growing passes all of it: November 2026 was missing for a month with every check green.
assert_query "last month is loaded by the 14th" "
    SELECT max(started_at) >= toStartOfMonth(today() - 13) - INTERVAL 1 DAY
    FROM \`$DB\`.lichess_games"
# On (started_at, game_id), not on game_id alone, and the difference is whether this runs at
# all. assert_unique groups by the key given, and 8.3 billion distinct game ids is 8.3 billion
# groups - the query died with "Query memory limit exceeded: would use 7.45 GiB" and the spill
# to disk at 3 GB does not save a group-by that large. (started_at, game_id) is the whole sort
# key, so optimize_aggregation_in_order streams it in constant memory. What it cannot see is
# the same game id under a different started_at, which no reload produces: lichess writes one
# start time per game and a second copy carries the same one.
#
# Constant memory is not constant time. Over the whole table this reads every row in sort order
# out of R2 in one stream, and the run that began 2026-12-01 22:59 was still inside this single
# query 18.8 days later - 1,628,107 s, 8,315,708,510 rows, about 5,100 rows a second - when a
# server restart killed it. The group-by is not the cost; eight billion rows fetched one stream
# at a time over the network, against two hundred other loaders, is.
#
# And it is worse than slow. dataset_init takes a per-action lock, so for as long as that run
# sat here every scheduled run answered "another instance of lichess/monitor is running;
# exiting" - and exited 0. Twenty-nine of them between 2026-12-02 and 2026-12-20. The dataset
# went eighteen days unchecked and nothing reported it, which is the opposite of a monitor.
#
# So the default is the recent window: the same one the checks below use, and the only part a
# reload can disturb, because lichess republishes a month, it does not rewrite 2013. That reads
# 270,912,914 rows and 3.78 GiB in 58 seconds, measured while the server was still busy loading
# parts after a restart. Set LICHESS_FULL_UNIQUE=1 to sweep the whole table, and expect days.
if [ "${LICHESS_FULL_UNIQUE:-0}" = 1 ]; then
    assert_query "games are unique" "
        SELECT max(c) = 1 FROM (
            SELECT count() AS c FROM \`$DB\`.lichess_games GROUP BY started_at, game_id
            SETTINGS optimize_aggregation_in_order = 1, max_bytes_before_external_group_by = 3000000000)"
else
    assert_query "games are unique over the last 90 days" "
        SELECT max(c) = 1 FROM (
            SELECT count() AS c FROM \`$DB\`.lichess_games WHERE $RECENT GROUP BY started_at, game_id
            SETTINGS optimize_aggregation_in_order = 1, max_bytes_before_external_group_by = 3000000000)"
fi

# The parser's own invariants. A clock array is written one entry a ply or not at all, so a
# length that is neither is the parser having lost its place inside a comment.
# Clocks and evals are not in the early years at all - lichess added them to the export
# later - so this says only that when a clock array is written it is written one entry a ply.
# A length that is neither 0 nor length(moves) is the parser losing its place in a comment.
# Bounded, not forbidden. 132 games of 270,908,969 in the last ninety days have a clock array
# that is neither empty nor one entry a ply, and every one of them is *short* - between one
# and nine entries fewer than there are moves, never more. That is lichess's export leaving
# the clock comment off a move, not the parser losing its place in a comment, which would
# produce lengths unrelated to the move count. One in two million.
assert_query "clock arrays are empty or one entry a ply" "
    SELECT countIf(length(clocks) != 0 AND length(clocks) != length(moves)) / count() < 0.00001
       AND countIf(length(clocks) > length(moves)) = 0
    FROM \`$DB\`.lichess_games WHERE $RECENT"
assert_query "every game has moves and a result" "
    SELECT countIf(empty(moves)) / count() < 0.02
       AND countIf(result NOT IN ('1-0', '0-1', '1/2-1/2', '*')) = 0
    FROM \`$DB\`.lichess_games WHERE $RECENT"
# A SAN token is at most seven characters and the alphabet is small. If this count climbs, the
# move splitter has started keeping comment text or annotation glyphs.
assert_query "moves are plausible SAN" "
    SELECT uniqExactArray(moves) < 20000 FROM (
        SELECT moves FROM \`$DB\`.lichess_games ORDER BY started_at DESC LIMIT 200000)"
assert_query "openings and speeds are recognised" "
    SELECT countIf(speed = '') / count() < 0.001 AND countIf(eco = '') / count() < 0.05
    FROM \`$DB\`.lichess_games WHERE $RECENT"

# White scores a little over half; it has done since records began and across every rating.
# A number far from this means the result column has been shifted or the sides swapped.
assert_query "white scores between 50 and 54 percent" "
    SELECT round(100 * (countIf(result = '1-0') + 0.5 * countIf(result = '1/2-1/2'))
                 / countIf(result != '*'), 1) BETWEEN 50 AND 54
    FROM \`$DB\`.lichess_games WHERE $RECENT"
assert_query "ratings are in the range lichess uses" "
    SELECT countIf(white_elo > 0 AND (white_elo < 400 OR white_elo > 3500)) / count() < 0.001
    FROM \`$DB\`.lichess_games WHERE $RECENT"

monitor_finish
