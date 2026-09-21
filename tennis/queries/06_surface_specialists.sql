-- Players whose game belongs to one surface. Win rate on clay against win rate everywhere else,
-- for anyone with a real career behind them.
SELECT
    player,
    countIf(surface = 'Clay') AS clay_matches,
    round(100 * countIf(surface = 'Clay' AND won) / countIf(surface = 'Clay'), 1) AS clay_win_pct,
    round(100 * countIf(surface != 'Clay' AND won) / countIf(surface != 'Clay'), 1) AS other_win_pct,
    clay_win_pct - other_win_pct AS clay_bonus
FROM (
    SELECT winner_name AS player, surface, 1 AS won FROM tennis_matches WHERE tour IN ('atp', 'wta')
    UNION ALL
    SELECT loser_name AS player, surface, 0 AS won FROM tennis_matches WHERE tour IN ('atp', 'wta'))
GROUP BY player
HAVING clay_matches >= 100 AND count() - clay_matches >= 100
ORDER BY clay_bonus DESC
LIMIT 25;
