#!/usr/bin/env bash
# runner: inline
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init

assert_min_rows soccer_events 3200000
assert_min_rows soccer_matches 1900
assert_min_rows soccer_players 3500
assert_min_rows soccer_tags 50

assert_query "the release is the 1,941 matches the paper describes" "
    SELECT count() = 1941 FROM \`$DB\`.soccer_matches"
assert_query "every event belongs to a match that is loaded" "
    SELECT countIf(m.match_id = 0) = 0 FROM \`$DB\`.soccer_events AS e
    LEFT JOIN \`$DB\`.soccer_matches AS m ON m.match_id = e.match_id"
# 380 is a 20-team league playing everyone twice; the Bundesliga has 18 teams and so 306.
assert_query "each league season is complete" "
    SELECT countIf((competition = 'Germany' AND c != 306)
                OR (competition != 'Germany' AND c != 380)) = 0 FROM
    (SELECT competition, count() AS c FROM \`$DB\`.soccer_matches
     WHERE competition IN ('England','Spain','Italy','France','Germany') GROUP BY competition)"

# The pitch is 0-100 from the acting team's view. Three events in the release are off it - one
# x = -1 and two y = 101 - and they are kept as published. If a fourth appears, the source has
# changed or the parse has.
assert_query "coordinates are on the pitch, bar the three known defects" "
    SELECT countIf(start_x < 0 OR start_x > 100 OR start_y < 0 OR start_y > 100) <= 3
    FROM \`$DB\`.soccer_events"
assert_query "an absent end position is null, never a coordinate" "
    SELECT countIf(end_x IS NULL) BETWEEN 1 AND 100000
       AND countIf(end_x < 0) = 0 FROM \`$DB\`.soccer_events"

# The tags carry the meaning; accurate and not-accurate should dominate and be the right way up.
assert_query "accurate outnumbers not accurate, about three to one" "
    SELECT countIf(has(tags, 1801)) > countIf(has(tags, 1802)) * 2 FROM \`$DB\`.soccer_events"
assert_query "passing is most of a football match" "
    SELECT countIf(event_name = 'Pass') / count() BETWEEN 0.4 AND 0.6 FROM \`$DB\`.soccer_events"
assert_query "every tag id in the events has a label" "
    SELECT count() = 0 FROM
    (SELECT DISTINCT arrayJoin(tags) AS t FROM \`$DB\`.soccer_events) AS e
    LEFT ANTI JOIN \`$DB\`.soccer_tags AS g ON g.tag = e.t"
assert_query "matches are the 2016-2018 window the release covers" "
    SELECT min(date) >= toDateTime('2016-06-01 00:00:00')
       AND max(date) <= toDateTime('2018-08-01 00:00:00') FROM \`$DB\`.soccer_matches"

monitor_finish
