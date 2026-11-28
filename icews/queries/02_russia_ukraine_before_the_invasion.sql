-- What Russia was doing to Ukraine, month by month, in the year before the full-scale invasion of
-- 24 February 2022, by CAMEO root: the share of verbal hostility (threats, accusations,
-- demands) and of material conflict (force, coercion) in everything coded.
--
-- CAMEO roots 01-09 are cooperation or neutral, 10-14 verbal conflict (demand, disapprove,
-- reject, threaten, protest), 15-20 material conflict (exhibit force posture, reduce relations,
-- coerce, assault, fight, mass violence).
SELECT
    toStartOfMonth(event_date) AS month,
    count() AS events,
    round(avg(intensity), 2) AS mean_goldstein,
    round(countIf(substring(cameo_code, 1, 2) BETWEEN '10' AND '14') / events, 3) AS verbal_conflict,
    round(countIf(substring(cameo_code, 1, 2) BETWEEN '15' AND '20') / events, 3) AS material_conflict,
    bar(material_conflict, 0, 0.6, 30) AS chart
FROM icews_events
WHERE source_country = 'Russian Federation' AND target_country = 'Ukraine'
  AND event_date BETWEEN '2021-01-01' AND '2022-06-30'
GROUP BY month
ORDER BY month;
