-- Deaths per 100 confirmed cases worldwide, by month. This is not the risk of dying from an
-- infection: in the spring of 2020 few people but the seriously ill were tested, and deaths follow
-- cases by some weeks.
SELECT
    toStartOfMonth(date) AS month,
    round(100 * sum(new_deceased) / sum(new_confirmed), 2) AS deaths_per_100_cases
FROM covid19
WHERE length(location_key) = 2 AND date >= '2020-03-01' AND date < '2022-09-01'
GROUP BY month
ORDER BY month
FORMAT Chart
SETTINGS chart_x = 'month', chart_y = 'deaths_per_100_cases';
