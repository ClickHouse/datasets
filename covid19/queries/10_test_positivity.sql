-- The share of tests that found a case, by week, in the United States, Italy and India. A high share
-- means that many infections were missed, so the case counts of those weeks are the least complete.
SELECT
    toMonday(date) AS week,
    transform(location_key, ['US', 'IT', 'IN'], ['United States', 'Italy', 'India'], '') AS country,
    round(100 * sum(new_confirmed) / sum(new_tested), 1) AS positive_percent
FROM covid19
WHERE location_key IN ('US', 'IT', 'IN') AND date >= '2020-03-16' AND date < '2022-06-06'
GROUP BY week, country
HAVING sum(new_tested) > 0
ORDER BY week, country
FORMAT Chart
SETTINGS chart_x = 'week', chart_y = 'positive_percent', chart_series = 'country';
