-- How the serve took over. Aces per match, and the share of points won behind a first serve, by
-- year: the racket and string technology of the 1990s shows up here as a step change that has
-- never come back down.
SELECT
    toYear(tourney_date) AS year,
    count() AS matches,
    round(avg(w_ace + l_ace), 1) AS aces_per_match,
    round(100 * sum(w_1stWon + l_1stWon) / sum(w_1stIn + l_1stIn), 1) AS first_serve_won_pct
FROM tennis_matches
WHERE tour = 'atp' AND w_svpt > 0 AND l_svpt > 0
GROUP BY year
HAVING matches > 100
ORDER BY year
FORMAT Chart
SETTINGS chart_y = 'aces_per_match';
