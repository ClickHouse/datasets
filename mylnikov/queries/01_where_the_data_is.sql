-- Where the coverage actually is. This is a volunteer-collected database, so the map it draws is of
-- where people ran wardriving apps rather than where Wi-Fi exists.
SELECT
    round(lat) AS lat_band,
    count() AS access_points
FROM mylnikov_wifi
GROUP BY lat_band
HAVING access_points > 10000
ORDER BY lat_band DESC
FORMAT Chart
SETTINGS chart_type = 'bar';
