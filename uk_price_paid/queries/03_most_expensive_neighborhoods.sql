-- The most expensive neighborhoods since 2020 (at least 100 sales).
SELECT town, district, count() AS c, round(avg(price)) AS price, bar(price, 0, 5000000, 100)
FROM uk_price_paid WHERE date >= '2020-01-01' GROUP BY town, district HAVING c >= 100 ORDER BY price DESC LIMIT 1000;
