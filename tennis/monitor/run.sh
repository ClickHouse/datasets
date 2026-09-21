#!/usr/bin/env bash
# runner: inline
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init

assert_min_rows tennis_matches 400000
assert_min_rows tennis_players 10000

assert_query "every tour is loaded" "
    SELECT uniqExact(tour) = 5 FROM \`$DB\`.tennis_matches"

# The amateur records start at the first Wimbledon; nothing can predate it, and nothing can be from
# next year.
assert_query "matches fall between 1877 and today" "
    SELECT min(tourney_date) >= '1877-01-01' AND max(tourney_date) <= today() + 30
    FROM \`$DB\`.tennis_matches"

# The source updates daily and the tours play most weeks of the year, so a table whose newest match
# is months old means the rebuild has quietly stopped working.
assert_query "the newest match is recent" "
    SELECT max(tourney_date) >= today() - 45 FROM \`$DB\`.tennis_matches"

assert_query "every match has two players and a score" "
    SELECT countIf(winner_id = '' OR loser_id = '' OR winner_name = '' OR loser_name = '') = 0
       AND countIf(score = '') / count() < 0.01
    FROM \`$DB\`.tennis_matches"

assert_query "a match is not won by the player who lost it" "
    SELECT count() = 0 FROM \`$DB\`.tennis_matches WHERE winner_id = loser_id"

# Serve statistics are only recorded for the modern game, but where they exist they have to add up:
# first serves in cannot exceed points served.
assert_query "serve statistics are consistent where they exist" "
    SELECT countIf(w_1stIn > w_svpt OR l_1stIn > l_svpt OR w_1stWon > w_1stIn OR l_1stWon > l_1stIn) = 0
    FROM \`$DB\`.tennis_matches WHERE w_svpt > 0 AND l_svpt > 0"

assert_query "about half the matches carry serve statistics" "
    SELECT countIf(w_svpt > 0) / count() BETWEEN 0.3 AND 0.9 FROM \`$DB\`.tennis_matches"

# The in-progress files are small by nature - a few tournaments' worth - and they should never
# overlap the yearly files they eventually become part of.
assert_query "matches in progress are few and not duplicated" "
    SELECT countIf(live = 1) < 2000
       AND (SELECT count() FROM (
              SELECT tourney_id, match_num FROM \`$DB\`.tennis_matches WHERE live = 1
              INTERSECT
              SELECT tourney_id, match_num FROM \`$DB\`.tennis_matches WHERE live = 0)) = 0
    FROM \`$DB\`.tennis_matches"

assert_query "players join to matches" "
    SELECT countIf(p.player_id = '') / count() < 0.02 FROM (
        SELECT DISTINCT winner_id FROM \`$DB\`.tennis_matches WHERE tour IN ('atp', 'atp_quali')
    ) AS m LEFT JOIN \`$DB\`.tennis_players AS p ON m.winner_id = p.player_id"

assert_query "a ranking list is a ranking" "
    SELECT count() = 0 OR (countIf(rank = 0) = 0 AND countIf(points = 0) / count() < 0.1)
    FROM \`$DB\`.tennis_rankings"

monitor_finish
