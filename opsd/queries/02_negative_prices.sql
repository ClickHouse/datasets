-- Negative electricity prices: hours when there was so much wind and solar that generators paid
-- to keep running rather than shut down. They are the clearest market signal of what a high
-- renewables share does, and they were almost unheard of before 2015.
SELECT country, toYear(time) AS year,
       countIf(value < 0) AS negative_hours,
       round(min(value), 1) AS lowest_eur_mwh,
       round(avg(value), 1) AS mean_eur_mwh
FROM opsd
WHERE variable = 'price_day_ahead' AND zone = ''
GROUP BY country, year
HAVING negative_hours > 0
ORDER BY negative_hours DESC
LIMIT 1000;
