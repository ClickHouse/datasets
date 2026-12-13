-- The most densely populated hexagons on Earth.
SELECT h3, lat, lon, population FROM kontur_population ORDER BY population DESC LIMIT 1000;
