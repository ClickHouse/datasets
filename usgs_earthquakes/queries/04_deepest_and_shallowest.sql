-- Where deep earthquakes happen: subduction zones show up as the regions with a deep median.
SELECT
    substring(place, position(place, ', ') + 2) AS region,
    count() AS events,
    round(median(depth)) AS median_depth_km,
    round(max(depth)) AS max_depth_km
FROM usgs_earthquakes
WHERE type = 'earthquake' AND depth > 0 AND region != ''
GROUP BY region
HAVING events > 2000
ORDER BY median_depth_km DESC
LIMIT 1000;
