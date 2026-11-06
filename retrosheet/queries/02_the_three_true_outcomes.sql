-- A century of baseball in one table, five years at a time.
--
-- Strikeouts per game have tripled since 1920 and have never once fallen for long. Hits have
-- gone the other way. Runs per game, though, are almost exactly where they started: the game
-- has been rebuilt around the strikeout and the home run without scoring any more than it did
-- when Babe Ruth was playing.
--
-- The two obvious dents are real. 1965-69 is the second dead-ball era, which ended with the
-- mound being lowered. The last row is the pitch clock, introduced in 2023: twenty-five
-- minutes off the length of a game, and nothing else about it changed at all.
SELECT intDiv(toYear(date), 5) * 5 AS era,
       round(sum(visitor_so + home_so) / count(), 1) AS strikeouts_per_game,
       round(sum(visitor_bb + home_bb) / count(), 1) AS walks,
       round(sum(visitor_hr + home_hr) / count(), 2) AS home_runs,
       round(sum(visitor_h + home_h) / count(), 1) AS hits,
       round(sum(visitor_score + home_score) / count(), 2) AS runs,
       round(avg(nullIf(duration_minutes, -1))) AS minutes
FROM retrosheet_games
WHERE game_type = 'regular season' AND toYear(date) >= 1920
GROUP BY era
ORDER BY era;
