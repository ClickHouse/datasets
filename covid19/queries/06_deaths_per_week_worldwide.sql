-- Deaths per week worldwide. Only country keys (two letters) are summed, because the regions and
-- counties inside them are in the same table and would be counted again.
SELECT toMonday(date) AS week, sum(new_deceased) AS deaths
FROM covid19
WHERE length(location_key) = 2 AND date >= '2020-01-06' AND date < '2022-09-05'
GROUP BY week
ORDER BY week
FORMAT Chart
SETTINGS chart_x = 'week', chart_y = 'deaths';
