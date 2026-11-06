-- What is here: every championship season, and how the sport changed shape.
SELECT r.year AS year,
       count() AS races,
       uniqExact(res.driver_id) AS drivers,
       uniqExact(res.constructor_id) AS constructors,
       round(avg(r.laps * r.course_length), 1) AS avg_race_km
FROM f1db_races AS r
INNER JOIN f1db_race_results AS res ON res.race_id = r.id
GROUP BY year
ORDER BY year;
