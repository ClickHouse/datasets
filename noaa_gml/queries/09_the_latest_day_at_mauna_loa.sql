-- The latest single day at Mauna Loa. The daily file runs a few days ahead of the weekly one.
SELECT date, average AS ppm
FROM noaa_gml_daily
WHERE site = 'mlo'
ORDER BY date DESC
LIMIT 1;
