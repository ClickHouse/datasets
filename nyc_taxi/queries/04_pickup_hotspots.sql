-- Densest pickup locations (geohash precision 7, ~150 m cells) in 2015.
SELECT geohashEncode(pickup_longitude, pickup_latitude, 7) AS cell, count() AS pickups, any(pickup_ntaname) AS neighborhood
FROM nyc_taxi_trips WHERE pickup_date BETWEEN '2015-01-01' AND '2015-12-31' AND pickup_latitude BETWEEN 40.5 AND 41 AND pickup_longitude BETWEEN -74.3 AND -73.7
GROUP BY cell ORDER BY pickups DESC LIMIT 1000;
