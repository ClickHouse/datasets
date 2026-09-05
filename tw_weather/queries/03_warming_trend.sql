-- Annual mean temperature at Taipei (466920), the station with the longest record.
SELECT toYear(MeasuredDate) AS year, round(avg(Tx), 2) AS mean_temp, bar(mean_temp, 18, 26, 40)
FROM tw_weather WHERE StationId = '466920' AND Tx IS NOT NULL
GROUP BY year ORDER BY year;
