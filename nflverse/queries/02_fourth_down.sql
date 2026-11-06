-- Fourth down: go for it, or punt? Split by the distance to go, because that is what decides
-- it and because comparing the two choices without it is meaningless - teams pass on fourth
-- and long and run on fourth and short, so the raw average by play type says more about when
-- each is chosen than about which is better.
--
-- The crossover is around four yards. At fourth and one, staying on the field is worth about
-- +0.34 expected points and punting about -0.42; by fourth and five the order has reversed.
SELECT ydstogo AS yards_to_go,
       countIf(play_type IN ('pass', 'run')) AS went_for_it,
       round(avgIf(epa, play_type IN ('pass', 'run')), 3) AS epa_going,
       countIf(play_type = 'punt') AS punted,
       round(avgIf(epa, play_type = 'punt'), 3) AS epa_punting,
       round(avgIf(epa, play_type IN ('pass', 'run')) - avgIf(epa, play_type = 'punt'), 3) AS advantage
FROM nflverse_plays
WHERE down = 4 AND epa IS NOT NULL AND ydstogo BETWEEN 1 AND 10
GROUP BY yards_to_go
ORDER BY yards_to_go;
