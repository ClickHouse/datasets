-- What is in here: every category and region, its period and its number of series.
SELECT category, region,
       uniqExact(series, partner) AS series_count,
       min(time) AS first_interval,
       max(time) AS last_interval,
       count() AS total_rows
FROM smard
GROUP BY category, region
ORDER BY category, region;
