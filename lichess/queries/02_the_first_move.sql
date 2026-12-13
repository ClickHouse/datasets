-- What people open with, and whether it matters.
--
-- Players open 1. e4 better than two to one over 1. d4, and score slightly worse for it. The
-- quiet first moves score best of all, which says more about who plays them than about the
-- moves: 1. Nf3 and 1. c4 are the openings of players who have read a book.
SELECT moves[1] AS first_move,
       count() AS games,
       round(100 * count() / sum(count()) OVER (), 2) AS pct_of_all_games,
       round(100 * (countIf(result = '1-0') + 0.5 * countIf(result = '1/2-1/2'))
             / countIf(result != '*'), 1) AS white_score_pct,
       round(avg(length(moves))) AS mean_plies
FROM lichess_games
WHERE notEmpty(moves)
GROUP BY first_move
HAVING games > 10000
ORDER BY games DESC
LIMIT 1000;
