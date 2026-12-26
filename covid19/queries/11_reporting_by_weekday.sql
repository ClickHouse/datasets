-- Deaths are reported least on Sundays. The bars are the share of all deaths reported on each weekday;
-- an even spread would be 14.3% each, so the difference is in the offices that count.
SELECT
    dateName('weekday', date) AS weekday,
    round(100 * sum(new_deceased) / sum(sum(new_deceased)) OVER (), 2) AS percent_of_deaths
FROM covid19
WHERE length(location_key) = 2 AND date >= '2020-03-02' AND date < '2022-09-05'
GROUP BY weekday, toDayOfWeek(date)
ORDER BY toDayOfWeek(date)
FORMAT Chart
SETTINGS chart_type = 'bar', chart_x = 'weekday', chart_y = 'percent_of_deaths';
