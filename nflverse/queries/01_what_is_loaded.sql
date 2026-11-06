-- Every season, and how the game's shape has changed. The pass/run balance is the story.
SELECT season,
       count() AS plays,
       uniqExact(game_id) AS games,
       countIf(play_type = 'pass') AS passes,
       countIf(play_type = 'run') AS runs,
       round(countIf(play_type = 'pass') / nullIf(countIf(play_type IN ('pass','run')), 0), 3) AS pass_share
FROM nflverse_plays
GROUP BY season
ORDER BY season;
