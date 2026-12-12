-- The world's mood, by year. quad_class splits CAMEO into verbal/material cooperation and
-- conflict; the Goldstein scale weights each event type from -10 to +10. Weighted by
-- num_mentions, because an event reported once and an event reported ten thousand times are not
-- equally present in the record.
SELECT year,
       count() AS events,
       round(100 * countIf(quad_class = 4) / count(), 2) AS pct_material_conflict,
       round(sum(goldstein_scale * num_mentions) / sum(num_mentions), 3) AS weighted_goldstein,
       round(sum(avg_tone * num_mentions) / sum(num_mentions), 3) AS weighted_tone
FROM gdelt_events
WHERE year BETWEEN 1979 AND toYear(today()) AND goldstein_scale IS NOT NULL
GROUP BY year ORDER BY year
FORMAT Chart
SETTINGS chart_y = 'weighted_goldstein, weighted_tone';
