-- The largest earthquakes on record, with where they were and how deep.
SELECT toDate(time) AS date, round(mag, 1) AS magnitude, magType, round(depth) AS depth_km, place
FROM usgs_earthquakes FINAL
WHERE type = 'earthquake'
ORDER BY mag DESC
LIMIT 1000;
