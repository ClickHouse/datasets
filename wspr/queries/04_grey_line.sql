-- The grey line, measured. On the low bands a path opens around sunrise and sunset at one end,
-- and averaging eighteen years of 80 m spots by hour of day shows it without any model.
SELECT toHour(time) AS utc_hour,
       count() AS spots,
       round(median(distance_km)) AS median_km,
       round(avg(snr_db), 1) AS avg_snr
FROM wspr_spots
WHERE band = 3 AND distance_km > 1000
GROUP BY utc_hour
ORDER BY utc_hour;
