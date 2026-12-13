-- The wettest days ever recorded (sum of hourly precipitation per station and day).
SELECT StationId, toDate(MeasuredDate) AS day, round(sum(Precp), 1) AS mm
FROM tw_weather WHERE Precp IS NOT NULL
GROUP BY StationId, day ORDER BY mm DESC LIMIT 1000;
