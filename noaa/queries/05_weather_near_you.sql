-- Recent daily weather at the station nearest to a point (here: Amsterdam).
WITH (SELECT id FROM noaa_stations ORDER BY geoDistance(lon, lat, 4.9, 52.37) ASC LIMIT 1) AS nearest
SELECT date, tempMin / 10 AS min_c, tempMax / 10 AS max_c, precipitation / 10 AS precip_mm, name
FROM noaa WHERE station_id = nearest ORDER BY date DESC LIMIT 1000;
