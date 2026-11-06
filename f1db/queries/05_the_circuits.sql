-- Every circuit that has held a championship race, most-used first.
SELECT c.full_name AS circuit,
       c.place_name AS place,
       c.country_id AS country,
       count() AS races,
       min(r.year) AS first,
       max(r.year) AS last,
       round(c.length, 3) AS km
FROM f1db_races AS r
INNER JOIN f1db_circuits AS c ON c.id = r.circuit_id
GROUP BY circuit, place, country, km
ORDER BY races DESC
LIMIT 1000;
