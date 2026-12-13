-- Coffee shops within 500 m of a point (Times Square).
SELECT name, address, round(greatCircleDistance(longitude, latitude, -73.9855, 40.7580)) AS meters
FROM foursquare_places WHERE arrayExists(l -> l LIKE '%Coffee Shop%', fsq_category_labels) AND greatCircleDistance(longitude, latitude, -73.9855, 40.7580) < 500 AND date_closed IS NULL ORDER BY meters LIMIT 1000;
