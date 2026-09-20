-- Where the coverage actually is. This is a volunteer-collected database, so the map it draws is of
-- where people ran wardriving apps rather than where Wi-Fi exists.
SELECT
    round(lat) AS lat_band,
    count() AS access_points,
    bar(count(), 0, max(count()) OVER (), 60) AS chart
FROM mylnikov_wifi
GROUP BY lat_band
HAVING access_points > 10000
ORDER BY lat_band DESC;
