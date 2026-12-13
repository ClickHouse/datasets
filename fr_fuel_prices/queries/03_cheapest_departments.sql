-- Where diesel is cheapest in France today, by department. Each station's latest report counts once, as long as it is less than a week old.
--
-- The department is the first two digits of the postcode (three for overseas), which puts both
-- Corsican departments under 20.
WITH latest AS
(
    SELECT station_id, argMax(price, time) AS price, max(time) AS at
    FROM fr_fuel_prices
    WHERE fuel = 'Gazole' AND time >= now() - INTERVAL 30 DAY
    GROUP BY station_id
    HAVING at >= now() - INTERVAL 7 DAY
)
SELECT
    if(startsWith(s.postcode, '97'), substring(s.postcode, 1, 3), substring(s.postcode, 1, 2)) AS department,
    count() AS stations,
    round(avg(toFloat64(l.price)), 3) AS avg_diesel,
    min(l.price) AS cheapest,
    max(l.price) AS dearest
FROM latest AS l
INNER JOIN
(
    SELECT station_id, postcode FROM fr_fuel_prices_stations
    WHERE year = (SELECT max(year) FROM fr_fuel_prices_stations)
) AS s USING (station_id)
WHERE l.price BETWEEN 0.3 AND 4
GROUP BY department
HAVING stations >= 20
ORDER BY avg_diesel
LIMIT 1000;
