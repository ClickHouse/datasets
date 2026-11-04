-- One animal's whole track, thinned to a point a day, ready to draw on a map.
SELECT toDate(time) AS day, round(avg(lon), 4) AS lon, round(avg(lat), 4) AS lat, count() AS fixes
FROM movebank_events
WHERE (study_id, individual) = (
    SELECT (study_id, individual) FROM movebank_events
    WHERE taxon != '' GROUP BY study_id, individual ORDER BY count() DESC LIMIT 1)
GROUP BY day
ORDER BY day
LIMIT 1000;
