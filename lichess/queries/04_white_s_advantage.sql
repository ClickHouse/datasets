-- Does moving first help a beginner as much as it helps a master?
--
-- Only evenly-matched games count here, so that the rating gap cannot explain the result.
-- White scores a shade over 51% almost everywhere, and the advantage does not grow with
-- strength the way chess lore says it should. What does grow is the draw rate, which roughly
-- doubles from club player to master.
SELECT intDiv((white_elo + black_elo) / 2, 200) * 200 AS rating_band,
       count() AS games,
       round(100 * (countIf(result = '1-0') + 0.5 * countIf(result = '1/2-1/2')) / count(), 2) AS white_score_pct,
       round(100 * countIf(result = '1/2-1/2') / count(), 2) AS draw_pct
FROM lichess_games
WHERE result != '*' AND white_elo > 0 AND abs(white_elo - black_elo) < 100
GROUP BY rating_band
HAVING games > 10000
ORDER BY rating_band;
