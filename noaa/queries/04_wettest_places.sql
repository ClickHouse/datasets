-- The wettest places on Earth: stations with the highest average annual precipitation (min 10 years of data).
SELECT station_id, any(name) AS name, any(location) AS location, round(sum(precipitation) / 10 / uniqExact(toYear(date))) AS mm_per_year
FROM noaa WHERE date >= '2000-01-01'
GROUP BY station_id HAVING uniqExact(toYear(date)) >= 10 ORDER BY mm_per_year DESC LIMIT 1000;
