-- Coaches have been persuaded. The share of fourth downs where the offence stayed on the field,
-- by season.
SELECT season,
       countIf(play_type IN ('pass','run')) AS went_for_it,
       countIf(play_type = 'punt') AS punts,
       countIf(play_type = 'field_goal') AS field_goals,
       round(100 * countIf(play_type IN ('pass','run'))
             / nullIf(countIf(play_type IN ('pass','run','punt','field_goal')), 0), 1) AS pct_went
FROM nflverse_plays
WHERE down = 4
GROUP BY season
ORDER BY season
FORMAT Chart
SETTINGS chart_y = 'went_for_it, punts, field_goals';
