-- Career match wins on the main tours. One row is one match seen from the winner's side, so a
-- player's record comes from unrolling the table into one row per participant first.
SELECT
    player,
    any(country) AS country,
    countIf(won) AS wins,
    countIf(NOT won) AS losses,
    round(100 * countIf(won) / count(), 1) AS win_pct
FROM (
    SELECT winner_name AS player, winner_ioc AS country, 1 AS won
    FROM tennis_matches WHERE tour IN ('atp', 'wta')
    UNION ALL
    SELECT loser_name AS player, loser_ioc AS country, 0 AS won
    FROM tennis_matches WHERE tour IN ('atp', 'wta'))
GROUP BY player
ORDER BY wins DESC
LIMIT 1000;
