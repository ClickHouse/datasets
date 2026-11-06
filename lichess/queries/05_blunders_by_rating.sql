-- How often a move throws away three pawns, by rating.
--
-- `evals` is Stockfish's opinion after each ply, so the difference between consecutive entries
-- is what the move cost. A blunder rate falling by half from 800 to 2400 is most of what
-- separates those players: strong players do not find more brilliancies, they hang fewer
-- pieces.
--
-- Games with a forced mate in them are excluded, because a mate score is encoded as 30000
-- minus the distance rather than as a number of pawns, and differencing it would be nonsense.
WITH swings AS (
    SELECT intDiv((white_elo + black_elo) / 2, 400) * 400 AS rating_band,
           arrayMap(i -> abs(toInt32(evals[i]) - toInt32(evals[i - 1])),
                    range(2, length(evals) + 1)) AS cost
    FROM lichess_games
    WHERE length(evals) > 10 AND white_elo > 0 AND arrayAll(e -> abs(e) < 10000, evals)
)
SELECT rating_band,
       count() AS analysed_games,
       round(100 * sum(arrayCount(x -> x >= 300, cost)) / sum(length(cost)), 2) AS pct_moves_losing_3_pawns,
       round(avg(arrayMax(arrayPushBack(cost, 0)))) AS mean_worst_move_centipawns
FROM swings
GROUP BY rating_band
HAVING analysed_games > 5000
ORDER BY rating_band;
