-- Daily new cases in the United States and their 7-day centered moving average. The average is a
-- window function; seven days, because fewer cases are reported on weekends and more after them.
SELECT
    date, new_confirmed,
    round(avg(new_confirmed) OVER (ORDER BY date ROWS BETWEEN 3 PRECEDING AND 3 FOLLOWING)) AS cases_smoothed
FROM covid19
WHERE location_key = 'US' AND date >= '2020-03-01' AND date < '2022-09-12'
ORDER BY date
FORMAT Chart
SETTINGS chart_x = 'date', chart_y = 'new_confirmed, cases_smoothed';
