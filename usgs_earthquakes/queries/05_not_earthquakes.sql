-- The catalog is not only earthquakes: it also holds quarry blasts, explosions, ice quakes,
-- landslides and the occasional sonic boom.
SELECT type, count() AS events, toDate(min(time)) AS first, toDate(max(time)) AS last
FROM usgs_earthquakes
GROUP BY type
ORDER BY events DESC;
