-- Quarterbacks by expected points added per dropback, for anyone with a thousand of them.
SELECT passer_player_name AS passer,
       count() AS dropbacks,
       round(sum(epa), 1) AS total_epa,
       round(avg(epa), 4) AS epa_per_play,
       round(100 * avg(complete_pass), 1) AS completion_pct,
       min(season) AS first,
       max(season) AS last
FROM nflverse_plays
WHERE passer_player_name != '' AND epa IS NOT NULL
GROUP BY passer
HAVING dropbacks >= 1000
ORDER BY epa_per_play DESC
LIMIT 25;
