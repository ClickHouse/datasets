-- Species observed in Central Park, New York.
SELECT name, count() AS c FROM inaturalist_observations WHERE lat BETWEEN 40.764 AND 40.800 AND lon BETWEEN -73.982 AND -73.949 AND rank = 'species' GROUP BY name ORDER BY c DESC LIMIT 1000;
