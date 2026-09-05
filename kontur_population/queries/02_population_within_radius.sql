-- Population within 50 km of a point (Paris).
SELECT round(sum(population)) AS population FROM kontur_population WHERE greatCircleDistance(lon, lat, 2.35, 48.85) < 50000;
