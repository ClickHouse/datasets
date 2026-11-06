-- How much is here, and how lichess grew.
--
-- The site opened in 2010 and the database starts in January 2013 with 121,332 games in the
-- month. It now does that before breakfast.
--
-- The last two columns are why this query is first. Clocks and evaluations are not in the
-- early exports at all - lichess added them later - so any question about time trouble or
-- blunders has a start date, and it is not 2013. Read it off here before trusting a trend.
SELECT toYear(started_at) AS year,
       count() AS games,
       uniqExact(white) AS players_as_white,
       round(avg(white_elo)) AS mean_rating,
       round(100 * countIf(notEmpty(clocks)) / count(), 1) AS pct_with_clocks,
       round(100 * countIf(notEmpty(evals)) / count(), 1) AS pct_analysed
FROM lichess_games
GROUP BY year
ORDER BY year;
