-- Deaths per week in four US states. New York had its worst weeks in the spring of 2020, and the
-- other three later. A week below zero is a correction: the state took back deaths it had reported.
SELECT
    toMonday(date) AS week,
    transform(location_key, ['US_NY', 'US_CA', 'US_TX', 'US_FL'],
        ['New York', 'California', 'Texas', 'Florida'], '') AS state,
    sum(new_deceased) AS deaths
FROM covid19
WHERE location_key IN ('US_NY', 'US_CA', 'US_TX', 'US_FL') AND date >= '2020-02-03' AND date < '2022-09-05'
GROUP BY week, state
ORDER BY week, state
FORMAT Chart
SETTINGS chart_x = 'week', chart_y = 'deaths', chart_series = 'state';
