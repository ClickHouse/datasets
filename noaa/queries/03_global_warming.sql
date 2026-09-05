-- Global mean of the yearly average temperature over long-running stations (stations with data in every year since 1950).
WITH long_running AS
(
    SELECT station_id FROM noaa WHERE date >= '1950-01-01' AND tempAvg != 0 GROUP BY station_id HAVING uniqExact(toYear(date)) = toYear(today()) - 1949
)
SELECT toYear(date) AS year, round(avg(tempAvg) / 10, 2) AS mean_temp_c, bar(mean_temp_c, 8, 14, 40)
FROM noaa WHERE station_id IN long_running AND tempAvg != 0 AND date >= '1950-01-01'
GROUP BY year ORDER BY year;
