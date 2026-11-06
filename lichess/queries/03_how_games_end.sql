-- Losing on time, by how fast the game is.
--
-- This is the clearest thing in the whole dataset. In UltraBullet - fifteen seconds for the
-- whole game - four games in five are decided by the flag rather than the position. In
-- classical chess it is one in twelve. Nothing else about how people play changes nearly as
-- much across the time controls as this does.
SELECT speed,
       count() AS games,
       round(100 * countIf(termination = 'Time forfeit') / count(), 1) AS time_forfeit_pct,
       round(100 * countIf(termination = 'Normal') / count(), 1) AS played_out_pct,
       round(100 * countIf(result = '1/2-1/2') / count(), 1) AS draw_pct,
       round(avg(length(moves))) AS mean_plies
FROM lichess_games
GROUP BY speed
ORDER BY games DESC;
