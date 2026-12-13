-- The week with the most deaths for each country, the most affected first.
SELECT location_key, argMax(week, deaths) AS worst_week, max(deaths) AS deaths_in_worst_week
FROM (SELECT location_key, toStartOfWeek(date) AS week, sum(new_deceased) AS deaths FROM covid19 WHERE length(location_key) = 2 GROUP BY location_key, week)
GROUP BY location_key ORDER BY deaths_in_worst_week DESC LIMIT 1000;
