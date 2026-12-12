-- One beacon's whole history on one band, which is exactly what the sort key is built for:
-- (band, tx_sign, time) makes this a single range scan rather than a scan of the month.
SELECT toStartOfMonth(time) AS month,
       count() AS spots,
       uniqExact(rx_sign) AS heard_by,
       max(distance_km) AS furthest_km,
       round(avg(snr_db), 1) AS avg_snr
FROM wspr_spots
WHERE band = 14 AND tx_sign = 'K1JT'
GROUP BY month
ORDER BY month
FORMAT Chart
SETTINGS chart_y = 'spots';
