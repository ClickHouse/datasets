-- How fast people send CW, year by year. The speed column starts in 2011; before that the files
-- had no such field and it is 0.
SELECT toYear(time) AS year,
       round(median(speed_wpm)) AS median_wpm,
       round(quantile(0.9)(speed_wpm)) AS p90_wpm,
       count() AS spots
FROM rbn_spots
WHERE tx_mode = 'CW' AND speed_wpm BETWEEN 5 AND 80
GROUP BY year
ORDER BY year;
