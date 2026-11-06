-- What the clock looks like when the game stops.
--
-- `clocks` is the reading after each ply, so `clocks[-1]` is what the player to move had left.
-- The median bullet game ends with thirteen seconds on the board and one in nine ends with
-- under two; in classical chess nobody is near the flag at all.
SELECT speed,
       count() AS games,
       round(quantile(0.5)(clocks[-1])) AS median_seconds_left,
       round(quantile(0.1)(clocks[-1])) AS tenth_percentile,
       round(100 * countIf(clocks[-1] <= 2) / count(), 1) AS pct_ending_under_2s
FROM lichess_games
WHERE notEmpty(clocks)
GROUP BY speed
ORDER BY games DESC;
