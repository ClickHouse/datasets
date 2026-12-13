-- The most common aircraft types last week.
SELECT t AS type, any(desc) AS description, uniq(icao) AS aircraft, count() * 10 AS positions_estimate FROM planes_sample10 WHERE date >= today() - 7 AND t != '' GROUP BY t ORDER BY aircraft DESC LIMIT 1000;
