-- The most observed species.
SELECT name, count() AS observations FROM inaturalist_observations WHERE rank = 'species' GROUP BY name ORDER BY observations DESC LIMIT 1000;
