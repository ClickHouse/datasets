-- The individuals that travelled furthest between any two of their fixes: migration, mostly.
SELECT taxon, individual, study_name,
       round(greatCircleDistance(argMin(lon, time), argMin(lat, time),
                                 argMax(lon, time), argMax(lat, time)) / 1000) AS start_to_end_km,
       count() AS fixes,
       dateDiff('day', min(time), max(time)) AS days_tracked
FROM movebank_events
WHERE taxon != ''
GROUP BY taxon, individual, study_name
HAVING fixes > 50
ORDER BY start_to_end_km DESC
LIMIT 1000;
