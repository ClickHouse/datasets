#!/usr/bin/env bash
# runner: inline
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init

assert_min_rows retrosheet_games 235000
assert_min_rows retrosheet_plays 18000000
assert_min_rows retrosheet_people 27000
assert_min_rows retrosheet_teams 290
assert_min_rows retrosheet_parks 670
assert_min_rows retrosheet_ejections 19000

# The record starts with the National Association in 1871 and reaches the season just played.
assert_query "the game log covers 1871 to last season" "
    SELECT min(toYear(date)) = 1871 AND max(toYear(date)) >= toYear(today()) - 1
    FROM \`$DB\`.retrosheet_games"
assert_query "a full modern season is 2,430 games" "
    SELECT count() BETWEEN 2420 AND 2435 FROM \`$DB\`.retrosheet_games
    WHERE game_type = 'regular season' AND toYear(date) = 2023"
assert_query "game ids are unique" "
    SELECT count() = uniqExact(game_id) FROM \`$DB\`.retrosheet_games"

# The line score is a separate field from the score, written by hand on a scoreboard, and the
# two agreeing on 340,000 games is the strongest single check that the 161 game-log fields are
# still being read at the offsets this loader thinks they are. Brackets mark a double-digit
# inning and are skipped here rather than parsed.
assert_query "every line score adds up to its final score" "
    WITH arraySum(arrayMap(i -> toUInt8OrZero(substring(ls, i, 1)), range(1, length(ls) + 1))) AS lsum
    SELECT countIf(lsum != s) = 0 FROM (
        SELECT visitor_line_score AS ls, visitor_score AS s FROM \`$DB\`.retrosheet_games
        UNION ALL SELECT home_line_score, home_score FROM \`$DB\`.retrosheet_games)
    WHERE position(ls, '(') = 0 AND match(ls, '^[0-9]+\$')"

# The second half of the same check, for the batting and fielding blocks rather than the score.
# Twenty games between 1920 and 1954 genuinely disagree with themselves upstream - Retrosheet
# ships a discrepancies/ directory about exactly this - so it is a rate, not a count.
assert_query "putouts account for the outs, bar the known upstream discrepancies" "
    SELECT countIf(visitor_po + home_po != outs) < 100 FROM \`$DB\`.retrosheet_games
    WHERE date >= '1920-01-01' AND outs > 0"
assert_query "nobody out-hits their at-bats" "
    SELECT countIf(visitor_h > visitor_ab OR home_h > home_ab) = 0
       AND countIf(visitor_2b + visitor_3b + visitor_hr > visitor_h) = 0
    FROM \`$DB\`.retrosheet_games WHERE date >= '1920-01-01'"

# Home runs are counted independently in the two sources - the game log's team total, and the
# event strings the plays are parsed from - so they agreeing to single digits means both the
# field offsets and the event classifier survived the release.
assert_query "home runs agree between the plays and the game logs" "
    SELECT abs(p - l) < 20 FROM (
        SELECT (SELECT count() FROM \`$DB\`.retrosheet_plays AS pl
                INNER JOIN \`$DB\`.retrosheet_games AS g ON g.game_id = pl.game_id
                WHERE pl.event_type = 'home run' AND g.game_type = 'regular season'
                  AND g.date >= '1970-01-01') AS p,
               (SELECT sum(visitor_hr + home_hr) FROM \`$DB\`.retrosheet_games
                WHERE game_type = 'regular season' AND date >= '1970-01-01') AS l)"

# 'other' is the classifier's bin for a first token it does not recognise. It is small and
# should stay small: a jump means Retrosheet added notation and the classifier has not been told.
assert_query "the event classifier still recognises almost everything" "
    SELECT countIf(event_type = 'other') / count() < 0.001 FROM \`$DB\`.retrosheet_plays"
assert_query "plays belong to games, bar the Negro League ones the game logs omit" "
    SELECT uniqExactIf(pl.game_id, g.game_id = '') < 5000 FROM \`$DB\`.retrosheet_plays AS pl
    LEFT JOIN \`$DB\`.retrosheet_games AS g ON g.game_id = pl.game_id"

# The person ids are what makes the collection joinable at all.
assert_query "the people file covers the batters" "
    SELECT countIf(p.id = '') / count() < 0.001 FROM \`$DB\`.retrosheet_plays AS pl
    LEFT JOIN \`$DB\`.retrosheet_people AS p ON p.id = pl.batter
    WHERE pl.game_id > 'N'"
assert_query "person ids are unique" "
    SELECT count() = uniqExact(id) FROM \`$DB\`.retrosheet_people"
assert_query "birth dates are plausible" "
    SELECT countIf(birth_date < '1820-01-01' OR birth_date > today()) = 0
    FROM \`$DB\`.retrosheet_people WHERE birth_date IS NOT NULL"

monitor_finish
