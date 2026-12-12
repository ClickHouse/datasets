-- Two solar cycles on 20 m, as the median path length people actually achieved each month.
-- Rising solar activity opens the long paths; at the bottom of the cycle the band goes short.
SELECT toStartOfMonth(time) AS month,
       count() AS spots,
       round(median(distance_km)) AS median_km,
       round(quantile(0.99)(distance_km)) AS p99_km
FROM wspr_spots
WHERE band = 14
GROUP BY month
ORDER BY month
FORMAT Chart
SETTINGS chart_y = 'spots';
