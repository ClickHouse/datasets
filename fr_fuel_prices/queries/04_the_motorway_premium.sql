-- How much more a litre costs on a French motorway, year by year. Motorway service areas (road type A) against every other station (R).
--
-- The gap is the price of not leaving the motorway: concession contracts, round-the-clock staffing
-- and a captive customer.
SELECT
    p.year,
    round(avgIf(toFloat64(p.price), s.road_type = 'A'), 3) AS motorway,
    round(avgIf(toFloat64(p.price), s.road_type = 'R'), 3) AS elsewhere,
    round(motorway - elsewhere, 3) AS premium,
    bar(premium, 0, 0.3, 40) AS premium_bar
FROM fr_fuel_prices AS p
INNER JOIN fr_fuel_prices_stations AS s ON s.station_id = p.station_id AND s.year = p.year
WHERE p.fuel = 'Gazole' AND p.price BETWEEN 0.3 AND 4
GROUP BY p.year
ORDER BY p.year;
