-- How the data was collected, and under which licence it was published.
SELECT s.license, e.sensor, uniqExact(e.study_id) AS studies, count() AS fixes
FROM movebank_events AS e
JOIN movebank_studies AS s ON e.study_id = s.study_id
GROUP BY s.license, e.sensor
ORDER BY fixes DESC;
