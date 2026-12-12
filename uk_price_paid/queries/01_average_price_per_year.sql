-- Average price per year.
SELECT toYear(date) AS year, round(avg(price)) AS price FROM uk_price_paid GROUP BY year ORDER BY year
FORMAT Chart;
