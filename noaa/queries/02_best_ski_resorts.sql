-- Which US ski resorts had the snowiest months? Joins stations above 1800 m with a list of resorts.
SELECT resort_name, total_snow / 1000 AS total_snow_m, resort_location, month_year
FROM
(
   WITH resorts AS
   (
       SELECT resort_name, state, (lon, lat) AS resort_location, 'US' AS code
       FROM noaa_ski_resorts
       WHERE lat IS NOT NULL
   )
   SELECT resort_name, highest_snow.station_id,
          geoDistance(resort_location.1, resort_location.2, station_location.1, station_location.2) / 1000 AS distance_km,
          highest_snow.total_snow, resort_location, station_location, month_year
   FROM
   (
       SELECT sum(snowfall) AS total_snow, station_id, any(location) AS station_location, month_year, substring(station_id, 1, 2) AS code
       FROM noaa
       WHERE date > '2017-01-01' AND station_id LIKE 'US%' AND elevation > 1800
       GROUP BY station_id, toYYYYMM(date) AS month_year
       ORDER BY total_snow DESC LIMIT 1000
   ) AS highest_snow
   INNER JOIN resorts ON highest_snow.code = resorts.code
   WHERE distance_km < 20
   ORDER BY resort_name ASC, total_snow DESC
   LIMIT 1 BY resort_name, station_id
)
ORDER BY total_snow DESC LIMIT 1000;
