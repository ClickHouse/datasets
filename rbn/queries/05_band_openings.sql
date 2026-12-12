-- A transatlantic opening, hour by hour: how many distinct European stations North American
-- skimmers heard on each band, through one day.
SELECT toStartOfHour(time) AS hour, band, uniqExact(tx_call) AS eu_stations
FROM rbn_spots
WHERE time >= '2024-11-23' AND time < '2024-11-25'
  AND rx_continent = 'NA' AND tx_continent = 'EU'
  AND band IN ('10m', '15m', '20m', '40m', '80m')
GROUP BY hour, band
ORDER BY hour, band
FORMAT Chart
SETTINGS chart_series = 'band';
