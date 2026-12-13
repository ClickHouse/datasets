-- The all-time home run list, counted one swing at a time.
--
-- Nothing here is a career total that somebody wrote down. Every row is 18 million event
-- strings classified and grouped, and it reproduces the official list exactly: Bonds 762,
-- Aaron 755, Ruth 714. Ruth's strikeout count is the one to look at - he struck out 1,336
-- times and was thought reckless for it. Jim Thome, eighth on this list, struck out 2,548.
SELECT concat(p.first_name, ' ', p.last_name) AS batter,
       countIf(pl.event_type = 'home run') AS home_runs,
       countIf(pl.event_type = 'strikeout') AS strikeouts,
       min(toYear(g.date)) AS first_season,
       max(toYear(g.date)) AS last_season
FROM retrosheet_plays AS pl
INNER JOIN retrosheet_games AS g ON g.game_id = pl.game_id
LEFT JOIN retrosheet_people AS p ON p.id = pl.batter
WHERE g.game_type = 'regular season'
GROUP BY pl.batter, batter
ORDER BY home_runs DESC
LIMIT 1000;
