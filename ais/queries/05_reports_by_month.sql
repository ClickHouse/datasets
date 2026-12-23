-- How many position reports there are for each month. The months of 2024 are higher because two feeds
-- overlap there: AISHub, which is worldwide, and NOAA's archive of the US coast.
SELECT toStartOfMonth(timestamp) AS month,
       count() AS reports
FROM ais_positions
GROUP BY month
ORDER BY month
FORMAT Chart;
