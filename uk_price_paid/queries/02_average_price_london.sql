-- Average price per year in London (uses the by_town_year projection).
SELECT toYear(date) AS year, round(avg(price)) AS price FROM uk_price_paid WHERE town = 'LONDON' GROUP BY year ORDER BY year
FORMAT Chart;
