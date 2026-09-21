-- Whether left-handers really do better. They are about a tenth of the tour, and the interesting
-- number is not how often they win but how often they win *against right-handers*.
SELECT
    tour,
    countIf(winner_hand = 'L' AND loser_hand = 'R') AS lefty_beats_righty,
    countIf(winner_hand = 'R' AND loser_hand = 'L') AS righty_beats_lefty,
    round(100 * lefty_beats_righty / (lefty_beats_righty + righty_beats_lefty), 1) AS lefty_win_pct
FROM tennis_matches
WHERE winner_hand IN ('L', 'R') AND loser_hand IN ('L', 'R')
GROUP BY tour
ORDER BY tour;
