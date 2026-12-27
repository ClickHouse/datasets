-- The waves of the pandemic in five countries, as deaths per day averaged over each week. They did
-- not come together: compare the spring of 2021 in India with the same months in the United Kingdom.
SELECT
    toMonday(date) AS week,
    transform(location_key, ['US', 'BR', 'IN', 'GB', 'IT'],
        ['United States', 'Brazil', 'India', 'United Kingdom', 'Italy'], '') AS country,
    round(sum(new_deceased) / 7, 1) AS deaths_per_day
FROM covid19
WHERE location_key IN ('US', 'BR', 'IN', 'GB', 'IT') AND date >= '2020-02-03' AND date < '2022-09-05'
GROUP BY week, country
ORDER BY week, country
FORMAT Chart
SETTINGS chart_x = 'week', chart_y = 'deaths_per_day', chart_series = 'country';
