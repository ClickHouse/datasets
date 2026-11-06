-- How to count a stolen base, and why `event_type` will not do it.
--
-- `event_type` classifies the first token of the event string, which is the batter's result.
-- But a runner can steal, be caught, or advance on a wild pitch *during* somebody else's
-- plate appearance, and then the batter's result is what gets classified. `K+SB2` is a
-- strikeout with a stolen base on the same pitch; its `event_type` is `strikeout`.
--
-- So counting steals by `event_type` loses about a tenth of them. Counting occurrences in the
-- string instead reproduces the game logs' independently-recorded season totals to within a
-- steal a season.
-- The `splitByChar` drops everything after the first full stop, which is the runner-advance
-- section, where a base already counted can be mentioned again.
SELECT toYear(g.date) AS season,
       countIf(pl.event_type = 'stolen base') AS by_event_type,
       sum(countSubstrings(splitByChar('.', pl.event)[1], 'SB')) AS by_counting_the_string,
       any(l.from_the_game_logs) AS from_the_game_logs
FROM retrosheet_plays AS pl
INNER JOIN retrosheet_games AS g ON g.game_id = pl.game_id
INNER JOIN (
    SELECT toYear(date) AS season, sum(visitor_sb + home_sb) AS from_the_game_logs
    FROM retrosheet_games WHERE game_type = 'regular season' GROUP BY season
) AS l ON l.season = toYear(g.date)
WHERE g.game_type = 'regular season' AND toYear(g.date) >= 2015
GROUP BY season
ORDER BY season;
